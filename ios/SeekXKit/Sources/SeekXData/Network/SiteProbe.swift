@_spi(SiteAccess) import SeekXCore
import Foundation
import SeekXTLS

/// 连一个域名的几步：直连时先取 ECH 公钥、不问 DNS；走 App 代理时先连代理、请它接到站点；照系统网络时先问 DNS
public enum CheckStep: Sendable {
    case keys, dns, proxyConnect, proxyTunnel, tcp, tls, http
}

/// 一步没通的原因
public enum CheckFailure: Equatable, Sendable {
    /// 系统 DNS 给的不是 Cloudflare 的地址，被污染了；还是照它连下去
    case polluted(String)
    case notResolved
    /// 等了 seconds 秒没有回应
    case timeout(seconds: Int)
    case reset
    case refused
    case unreachable
    /// 对方没说原因就关了连接
    case closed
    /// 证书和域名对不上，或者不可信
    case certificate
    /// 代理不肯替 app 接到站点
    case proxyRefused
    /// 代理说用户名或密码不对，或者它要用户名密码而没填
    case proxyAuth
    /// 几家加密 DNS 都没查到 ECH 公钥
    case noKeys
    /// ECH 公钥过期，握手被 Cloudflare 拒了
    case keysRejected
    case other
}

/// 一步的结果
public enum StepResult: Equatable, Sendable {
    /// ECH 公钥是 server 给的
    case keysFetched(DohServer, ms: Int)
    /// 系统 DNS 给的地址
    case resolved(String)
    /// 连上了：step 是连站点（TCP 连接）还是连代理
    case connected(CheckStep, ms: Int)
    /// 代理接到了站点，kind 是代理的类型
    case tunneled(ProxyKind, ms: Int)
    /// encrypted 是握手时域名用 ECH 加密了
    case handshaken(ms: Int, encrypted: Bool)
    case answered(ms: Int, status: Int)
    case failed(CheckStep, CheckFailure)

    public var step: CheckStep {
        switch self {
        case .keysFetched: .keys
        case .resolved: .dns
        case .connected(let step, _): step
        case .tunneled: .proxyTunnel
        case .handshaken: .tls
        case .answered: .http
        case .failed(let step, _): step
        }
    }

    /// 连接、转接、握手、请求这一步用了多久，别的步不算
    var ms: Int {
        switch self {
        case .connected(_, let ms), .tunneled(_, let ms), .handshaken(let ms, _), .answered(let ms, _): ms
        case .keysFetched, .resolved, .failed: 0
        }
    }
}

/// 一个域名测出来的每一步，没走到的步不在里面；via 是直连时连的 Cloudflare 节点、走 App 代理时连的代理，照系统网络时为 nil
public struct HostCheck: Sendable {
    public let host: String
    public let via: String?
    public let steps: [StepResult]

    /// 第一步没通的，都通时为 nil
    public var failure: (step: CheckStep, failure: CheckFailure)? {
        for result in steps {
            if case .failed(let step, let failure) = result { return (step, failure) }
        }
        return nil
    }

    /// 连接、转接、握手、请求一共用了多久
    public var ms: Int {
        steps.reduce(0) { $0 + $1.ms }
    }
}

/// 测连接时怎么连（测的都是挂在 Cloudflare 上的站点）
enum ProbeRoute {
    /// 直连：连 Cloudflare 节点 node，握手用 ECH 把域名加密
    case direct(node: String)
    /// 经 App 代理连，域名交给代理去查
    case proxy(ProxyServer)
    /// 照系统网络连；judgeDns 时检查系统 DNS 有没有被污染（手机设了代理时它给的可能是代理那边的地址，不检查）；proxy 是系统给站点设的 HTTP 代理
    case system(judgeDns: Bool, proxy: (host: String, port: Int)?)
}

/// 一步步测连一个站点的域名，每步记结果和用时，哪步没通就停（DNS 被污染时照样往下连，看连到的是什么）：
/// 直连时取 ECH 公钥、连 Cloudflare 节点；走 App 代理时连代理、请它接到站点；照系统网络时问系统 DNS、连它给的地址（系统设了 HTTP 代理时经它连）。
/// 之后都是握手、请求首页。证书照系统的信任校验，域名对不上算没通；请求站点首页先领名额，带着 app 平时的浏览器标识和 Cookie
final class SiteProbe {
    private let pacer: RequestPacer
    private let keys: EchKeys
    private let userAgent: () async throws -> String
    private let cookies: (URL) async -> String?

    init(pacer: RequestPacer, keys: EchKeys, userAgent: @escaping () async throws -> String, cookies: @escaping (URL) async -> String?) {
        self.pacer = pacer
        self.keys = keys
        self.userAgent = userAgent
        self.cookies = cookies
    }

    func check(_ host: String, _ route: ProbeRoute) async -> HostCheck {
        var steps: [StepResult] = []
        var plan: ProbePlan
        let via: String?
        switch route {
        case .direct(let node):
            via = node
            let started = ContinuousClock.now
            do {
                let set = try await keys.refresh()
                steps.append(.keysFetched(set.server, ms: milliseconds(since: started)))
                plan = ProbePlan(host: host, route: .direct, address: node, keys: set.keys, last: .http, timeout: checkStepTimeout)
            } catch {
                steps.append(.failed(.keys, .noKeys))
                return HostCheck(host: host, via: via, steps: steps)
            }
        case .proxy(let server):
            via = server.address
            plan = ProbePlan(host: host, route: server.kind == .http ? .httpProxy : .socksProxy, address: server.host, port: UInt16(server.port), username: server.username, password: server.password, last: .http, timeout: checkStepTimeout)
        case .system(_, let proxy):
            via = nil
            plan = ProbePlan(host: host, route: .system, address: proxy?.host, port: UInt16(proxy?.port ?? 0), last: .http, timeout: checkStepTimeout)
        }
        if let home = URL(string: "https://\(host)/") {
            plan.headers = [("User-Agent", (try? await userAgent()) ?? ""), ("Accept", "*/*")]
            if let cookie = await cookies(home) { plan.headers.append(("Cookie", cookie)) }
        }
        if host == NodeSeek.host, (try? await pacer.acquire(SiteWork.current, page: true)) == nil {
            return HostCheck(host: host, via: via, steps: steps)
        }
        let judgeDns = if case .system(let judge, _) = route { judge } else { false }
        let probed = (try? await probeConnection(plan)) ?? []
        steps += probed.map { result(of: $0, proxyKind: route.proxyKind, judgeDns: judgeDns, timeout: checkStepTimeout) }
        return HostCheck(host: host, via: via, steps: steps)
    }

    /// 连上 address 的 443 端口要多少毫秒，timeout 内连不上时为 nil；只连接不握手
    func connectMs(_ address: String, timeout: TimeInterval) async -> Int? {
        let steps = (try? await probeConnection(ProbePlan(host: NodeSeek.host, route: .direct, address: address, last: .tcp, timeout: timeout))) ?? []
        guard let step = steps.last, step.step == .tcp, step.failure == .none else { return nil }
        return step.ms
    }

    /// 测一个 Cloudflare 节点直连时用不用得了：取公钥，连 address，用 host 加密握手；能用时是握完手的结果（ms 是连接加握手），
    /// 不能用时是卡住的那一步。公钥过期被拒时重新查一次再测；每步最多等 timeout
    func reach(_ address: String, host: String, timeout: TimeInterval) async -> StepResult {
        let result = await reachOnce(address, host: host, timeout: timeout, keys: nil)
        guard result == .failed(.tls, .keysRejected) else { return result }
        guard let set = try? await keys.refresh() else { return .failed(.keys, .noKeys) }
        return await reachOnce(address, host: host, timeout: timeout, keys: set.keys)
    }

    private func reachOnce(_ address: String, host: String, timeout: TimeInterval, keys known: Data?) async -> StepResult {
        let current: Data
        if let known {
            current = known
        } else {
            guard let keys = try? await keys.current() else { return .failed(.keys, .noKeys) }
            current = keys
        }
        let plan = ProbePlan(host: host, route: .direct, address: address, keys: current, last: .tls, timeout: timeout)
        guard let steps = try? await probeConnection(plan), let last = steps.last else { return .failed(.tcp, .other) }
        let results = steps.map { result(of: $0, proxyKind: nil, judgeDns: false, timeout: timeout) }
        if case .failed = results.last { return results.last! }
        guard last.step == .tls else { return .failed(last.step.checkStep, .other) }
        return .handshaken(ms: steps.reduce(0) { $0 + $1.ms }, encrypted: last.encrypted)
    }

    /// 库测出来的一步写成给界面看的结果
    private func result(of step: ProbeStep, proxyKind: ProxyKind?, judgeDns: Bool, timeout: TimeInterval) -> StepResult {
        let kind = step.step.checkStep
        guard step.failure == .none else { return .failed(kind, step.failure.checkFailure(timeout: timeout)) }
        switch step.step {
        case .dns:
            let address = step.address ?? ""
            return judgeDns && !CloudflareRanges.contains(address) ? .failed(.dns, .polluted(address)) : .resolved(address)
        case .proxyConnect, .tcp: return .connected(kind, ms: step.ms)
        case .proxyTunnel: return .tunneled(proxyKind ?? .http, ms: step.ms)
        case .tls: return .handshaken(ms: step.ms, encrypted: step.encrypted)
        case .http: return .answered(ms: step.ms, status: step.status)
        }
    }
}

private extension ProbeRoute {
    var proxyKind: ProxyKind? {
        if case .proxy(let server) = self { return server.kind }
        return nil
    }
}

nonisolated private extension SeekxStep {
    var checkStep: CheckStep {
        switch self {
        case .dns: .dns
        case .proxyConnect: .proxyConnect
        case .proxyTunnel: .proxyTunnel
        case .tcp: .tcp
        case .tls: .tls
        case .http: .http
        }
    }
}

nonisolated private extension SeekxFailure {
    /// timeout 是这一步最多等了多久
    func checkFailure(timeout: TimeInterval) -> CheckFailure {
        switch self {
        case .timeout: .timeout(seconds: Int(timeout))
        case .refused: .refused
        case .reset: .reset
        case .unreachable: .unreachable
        case .closed: .closed
        case .notResolved: .notResolved
        case .certificate: .certificate
        case .echRejected: .keysRejected
        case .proxyRefused: .proxyRefused
        case .proxyAuth: .proxyAuth
        case .none, .cancelled, .echUnusable, .other: .other
        }
    }
}

/// 从 start 到现在多少毫秒
nonisolated func milliseconds(since start: ContinuousClock.Instant) -> Int {
    let elapsed = ContinuousClock.now - start
    return Int(elapsed.components.seconds * 1000 + elapsed.components.attoseconds / 1_000_000_000_000_000)
}
