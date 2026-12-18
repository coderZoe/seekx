@_spi(SiteAccess) import SeekXCore
import Foundation

private let modeKey = "network.mode"
private let nodesKey = "network.cloudflare.nodes"
private let fixedKey = "network.cloudflare.fixed"
private let bestKey = "network.cloudflare.best"

/// 节点列表一开始的几个：NodeSeek 自己在 Cloudflare 上的地址（2026-12-02 在国外查到）。Cloudflare 的节点哪个站点都能连
private let defaultNodes = ["104.26.10.72", "104.26.11.72", "172.67.70.75"]

/// app 怎么连站点，存在本机的值写死，不跟着名字变
public enum ConnectionMode: String, CaseIterable, Sendable {
    /// 免代理直连：手机设了系统代理时暂停，照系统网络
    case direct = "direct"
    /// App 代理：只给这个 app 用的代理
    case proxy = "proxy"
    /// 照系统网络
    case system = "system"
}

/// 要直连的站点（被拦，都挂在 Cloudflare 上），网络配置页上一个个测；hosts 是用到的域名
public enum CheckedSite: CaseIterable, Sendable {
    case site, images

    public var hosts: [String] {
        switch self {
        case .site: [NodeSeek.host]
        case .images: [NodeSeek.imageApiHost, NodeSeek.imageCdnHost]
        }
    }
}

/// 一个站点测出来的样子
public enum SiteStatus: Sendable {
    case untested
    case checking
    /// 每个域名测出来的每一步
    case checked([HostCheck])

    /// 第一个没通的域名卡在的那一步，都通了或者还没测完时为 nil
    public var failure: (step: CheckStep, failure: CheckFailure)? {
        guard case .checked(let hosts) = self else { return nil }
        return hosts.lazy.compactMap(\.failure).first
    }

    /// 最慢的那个域名用了多久
    public var ms: Int {
        guard case .checked(let hosts) = self else { return 0 }
        return hosts.map(\.ms).max() ?? 0
    }
}

/// 直连时用哪个 Cloudflare 节点：自动挑测速最快的，或者固定用列表里的一个
public enum CloudflareChoice: Equatable, Sendable {
    case auto
    case fixed(String)
}

/// 节点列表里的一个：measuring 时正在测；result 是上次测的，握完了手（能用）或者卡住的那一步，还没测过时为 nil
public struct CloudflareNode: Identifiable, Sendable {
    public let address: String
    public let measuring: Bool
    public let result: StepResult?

    public var id: String { address }

    /// 能用时连接加握手用了多久
    public var ms: Int? {
        if case .handshaken(let ms, _) = result { return ms }
        return nil
    }
}

/// 往节点列表里加一个的结果
public enum NodeAdding: Sendable {
    case added, notIPv4, listed
}

/// 正在找更快的节点：测到第几个、一共要测几个
public struct NodeScan: Equatable, Sendable {
    public let done: Int
    public let total: Int
}

/// 找更快的节点时的进度：每测完一个地址就变，单独放在这里，只有节点页盯着，别的页面不跟着重画
public final class NodeScanProgress: ObservableObject {
    /// 现在测到哪了，没在找时为 nil
    @Published public fileprivate(set) var scan: NodeScan?
}

/// 删掉的几个节点，交给 `restoreNodes` 能撤销；removed 是删前的位置和地址，fixed 是删前固定用的、也被删了的那个
public struct NodeRemoval: Sendable {
    let removed: [(offset: Int, element: String)]
    let fixed: String?
    let best: String?

    public var count: Int { removed.count }
}

/// 网络配置：选的连法（免代理直连、App 代理、系统网络）、手机设没设系统代理、存着的 App 代理、直连用的 Cloudflare 节点（列表、测速、自动优选或固定一个），
/// 以及测几个站点连不连得上。由这些算出 app 现在走的路，交给 `Connections`；自动优选又正在直连时，打开 app、换了网络、选了直连、手机关掉系统代理、
/// 直连的请求连不上时在后台测速换节点
public final class NetworkConfig: ObservableObject {
    /// 选的连法，默认免代理直连
    @Published public private(set) var mode: ConnectionMode {
        didSet { apply() }
    }

    /// 手机给站点设了系统代理：选了直连时这时暂停，照系统网络连
    @Published public private(set) var proxied: Bool {
        didSet { apply() }
    }

    /// 存着的 App 代理，还没设过为 nil
    @Published public private(set) var proxyServer: ProxyServer? {
        didSet { apply() }
    }

    /// 直连用哪个节点
    @Published public private(set) var cloudflare: CloudflareChoice {
        didSet { apply() }
    }

    /// 节点列表，按加进来的先后
    @Published private var addresses: [String] {
        didSet { apply() }
    }

    /// 测得最快的能用的节点
    @Published private var best: String? {
        didSet { apply() }
    }

    @Published private var results: [String: StepResult] = [:]
    @Published private var measuring: Set<String> = []

    /// 每个站点测出来的样子
    @Published public private(set) var sites: [CheckedSite: SiteStatus] = Dictionary(uniqueKeysWithValues: CheckedSite.allCases.map { ($0, .untested) })

    /// 找更快的节点时的进度
    public let scanProgress = NodeScanProgress()

    private let connections: Connections
    private let watch: NetworkWatch
    private let probe: SiteProbe
    private let proxySettings: ProxySettings
    private let defaults = UserDefaults.standard
    /// 正在给节点测速或者找更快的节点，这时不再开始另一次
    private var busy = false
    private var measuredAt: ContinuousClock.Instant?

    init(connections: Connections, watch: NetworkWatch, probe: SiteProbe, proxySettings: ProxySettings) {
        self.connections = connections
        self.watch = watch
        self.probe = probe
        self.proxySettings = proxySettings
        let defaults = UserDefaults.standard
        let addresses = defaults.string(forKey: nodesKey).map { $0.split(separator: ",").map(String.init) }.flatMap { $0.isEmpty ? nil : $0 } ?? defaultNodes
        mode = defaults.string(forKey: modeKey).flatMap(ConnectionMode.init(rawValue:)) ?? .direct
        proxied = watch.proxied
        proxyServer = proxySettings.server
        cloudflare = defaults.string(forKey: fixedKey).flatMap { addresses.contains($0) ? .fixed($0) : nil } ?? .auto
        self.addresses = addresses
        best = defaults.string(forKey: bestKey).flatMap { addresses.contains($0) ? $0 : nil }
        connections.direct.onTrouble = { [weak self] in self?.onNodeTrouble() }
        watch.onProxiedChange = { [weak self] in
            guard let self else { return }
            proxied = self.watch.proxied
            measureIfDirect()
        }
        watch.onNetworkChange = { [weak self] in self?.measureIfDirect() }
        // 建好时就定好路，开头几个请求不会走被污染的 DNS
        apply()
        measureIfDirect()
    }

    /// 自动优选用的节点：测得最快的，还没测出来时用列表里的第一个
    public var autoNode: String {
        best ?? addresses[0]
    }

    /// 节点列表，按加进来的先后
    public var nodes: [CloudflareNode] {
        addresses.map { CloudflareNode(address: $0, measuring: measuring.contains($0), result: results[$0]) }
    }

    /// 正在给节点测速
    public var measuringNodes: Bool {
        !measuring.isEmpty
    }

    /// app 现在实际怎么连
    public var inEffect: ConnectionMode {
        switch route {
        case .direct: .direct
        case .proxy: .proxy
        case .system: .system
        }
    }

    /// 选连法；还没存过 App 代理时选不了它，要先在代理服务器页存一个
    public func choose(_ mode: ConnectionMode) {
        if mode == .proxy, proxyServer == nil { return }
        defaults.set(mode.rawValue, forKey: modeKey)
        self.mode = mode
        measureIfDirect()
    }

    /// 存下代理服务器页填的，改用 App 代理；填得不对时不存，返回给用户看的原因
    public func saveProxy(kind: ProxyKind, host: String, port: String, username: String, password: String) -> String? {
        switch ProxyInput(kind: kind, host: host, port: port, username: username, password: password) {
        case .invalid(let reason):
            return reason
        case .valid(let server):
            proxySettings.save(server)
            proxyServer = server
            choose(.proxy)
            return nil
        }
    }

    public func chooseCloudflare(_ choice: CloudflareChoice) {
        if case .fixed(let address) = choice { defaults.set(address, forKey: fixedKey) } else { defaults.removeObject(forKey: fixedKey) }
        cloudflare = choice
    }

    /// 把 text 加进节点列表、马上测一次；不是 IPv4 地址、已经在列表里时不加
    public func addNode(_ text: String) -> NodeAdding {
        guard let address = ipv4(text) else { return .notIPv4 }
        if addresses.contains(address) { return .listed }
        saveNodes(addresses + [address])
        Task {
            await measure([address])
            pickBest()
        }
        return .added
    }

    /// 从节点列表里删掉这几个，至少留一个，一个都留不下时不删、返回 nil；固定用的被删时改回自动优选，自动优选挑的被删时重新挑。
    /// 返回的交给 `restoreNodes` 能撤销
    public func removeNodes(_ targets: Set<String>) -> NodeRemoval? {
        let removed = addresses.enumerated().filter { targets.contains($0.element) }.map { (offset: $0.offset, element: $0.element) }
        if removed.isEmpty || removed.count == addresses.count { return nil }
        let fixed: String? = if case .fixed(let address) = cloudflare, targets.contains(address) { address } else { nil }
        let removedBest = best.flatMap { targets.contains($0) ? $0 : nil }
        saveNodes(addresses.filter { !targets.contains($0) })
        if fixed != nil { chooseCloudflare(.auto) }
        if removedBest != nil {
            defaults.removeObject(forKey: bestKey)
            best = nil
            pickBest()
        }
        return NodeRemoval(removed: removed, fixed: fixed, best: removedBest)
    }

    /// 撤销删除：删掉的放回原来的位置；删前固定用的、自动优选挑中的是其中一个时，改回用它
    public func restoreNodes(_ removal: NodeRemoval) {
        var restored = addresses
        for (offset, address) in removal.removed where !restored.contains(address) {
            restored.insert(address, at: min(offset, restored.count))
        }
        saveNodes(restored)
        if let fixed = removal.fixed { chooseCloudflare(.fixed(fixed)) }
        if let best = removal.best { keepBest(best) }
    }

    /// 在这台手机的网络上找更快的节点：Cloudflare 公布的地址段每一块挑一个地址（`CloudflareRanges.spread`），先只测连接，
    /// 连得最快的 `scanHandshakes` 个再真握手，同时把列表里的也重测一遍；握得了手、比列表里最快的还快的，最多 `scanAddsMax` 个按快慢加到列表最后。
    /// 只往列表里加，不删不换已有的，找完再挑一次自动优选的；返回加了几个，正在测速或正在找时不找，返回 nil
    public func findFasterNodes() async -> Int? {
        guard !busy else { return nil }
        busy = true
        defer {
            busy = false
            scanProgress.scan = nil
        }
        let candidates = CloudflareRanges.spread()
        let total = candidates.count + scanHandshakes
        var done = 0
        scanProgress.scan = NodeScan(done: 0, total: total)
        let reached = await connectAll(candidates) {
            done += 1
            self.scanProgress.scan = NodeScan(done: done, total: total)
        }
        let shortlist = reached.sorted { $0.ms < $1.ms }.prefix(scanHandshakes).map(\.address)
        done = candidates.count + scanHandshakes - shortlist.count
        scanProgress.scan = NodeScan(done: done, total: total)
        async let listed: Void = measure(addresses)
        var shaken: [(address: String, result: StepResult)] = []
        await withTaskGroup(of: (String, StepResult).self) { group in
            for address in shortlist {
                group.addTask { (address, await self.probe.reach(address, host: NodeSeek.host, timeout: cloudflareTimeout)) }
            }
            for await (address, result) in group {
                done += 1
                scanProgress.scan = NodeScan(done: done, total: total)
                if result.handshakeMs != nil { shaken.append((address, result)) }
            }
        }
        await listed
        let fastest = addresses.compactMap { results[$0].flatMap(\.handshakeMs) }.min()
        let faster = shaken
            .compactMap { found in found.result.handshakeMs.map { (address: found.address, result: found.result, ms: $0) } }
            .filter { found in !addresses.contains(found.address) && (fastest.map { found.ms < $0 } ?? true) }
            .sorted { $0.ms < $1.ms }
            .prefix(scanAddsMax)
        for found in faster { results[found.address] = found.result }
        if !faster.isEmpty { saveNodes(addresses + faster.map(\.address)) }
        pickBest()
        return faster.count
    }

    /// 同时测每个站点的每个域名，测完一个站点更新一个；正在测时不再开始
    public func checkSites() {
        if sites.values.contains(where: { if case .checking = $0 { true } else { false } }) { return }
        for site in CheckedSite.allCases { sites[site] = .checking }
        let route = probeRoute
        for site in CheckedSite.allCases {
            Task {
                var checks: [HostCheck?] = Array(repeating: nil, count: site.hosts.count)
                await withTaskGroup(of: (Int, HostCheck).self) { group in
                    for (index, host) in site.hosts.enumerated() {
                        group.addTask { (index, await self.probe.check(host, route)) }
                    }
                    for await (index, check) in group { checks[index] = check }
                }
                sites[site] = .checked(checks.compactMap { $0 })
            }
        }
    }

    /// 给列表里的节点测速；正在测速或正在找更快的节点时不再开始
    public func measureCloudflare() {
        guard !busy else { return }
        busy = true
        Task {
            await measure(addresses)
            pickBest()
            busy = false
        }
    }

    /// 现在走的路：选了直连但手机设了系统代理时照系统网络；选了 App 代理但还没存过时照系统网络
    private var route: Route {
        switch mode {
        case .direct:
            if proxied { return .system }
            if case .fixed(let address) = cloudflare { return .direct(node: address) }
            return .direct(node: autoNode)
        case .proxy: return proxyServer.map(Route.proxy) ?? .system
        case .system: return .system
        }
    }

    /// 测连接时照现在走的路测
    private var probeRoute: ProbeRoute {
        switch connections.route {
        case .direct(let node): .direct(node: node)
        case .proxy(let server): .proxy(server)
        case .system: .system(judgeDns: !proxied, proxy: watch.httpProxy(for: NodeSeek.host).map { ($0.host, $0.port) })
        }
    }

    /// 算出的路交给 `Connections`
    private func apply() {
        connections.switchTo(route)
    }

    /// 自动优选又正在直连时测一次速：打开 app、换了网络、选了直连、手机关掉系统代理时调
    private func measureIfDirect() {
        guard case .direct = route, cloudflare == .auto else { return }
        measureCloudflare()
    }

    /// 直连的请求连不上：自动优选时在后台重新测速，离上次测速不到 `nodeRemeasureGap` 时不测
    private func onNodeTrouble() {
        guard cloudflare == .auto else { return }
        if let measuredAt, ContinuousClock.now - measuredAt < nodeRemeasureGap { return }
        measureCloudflare()
    }

    /// 同时测这几个节点（正在测的不再测），测完一个出一个。不换自动优选的，由调用的地方测完再挑
    private func measure(_ targets: [String]) async {
        measuredAt = .now
        let started = targets.filter { !measuring.contains($0) }
        measuring.formUnion(started)
        await withTaskGroup(of: (String, StepResult).self) { group in
            for address in started {
                group.addTask { (address, await self.probe.reach(address, host: NodeSeek.host, timeout: cloudflareTimeout)) }
            }
            for await (address, result) in group {
                results[address] = result
                measuring.remove(address)
            }
        }
    }

    /// 同时连这几个地址（最多 `scanParallel` 个一起），只连不握手，测完一个调一次 progress；返回连上了的和用时
    private func connectAll(_ targets: [String], progress: @escaping () -> Void) async -> [(address: String, ms: Int)] {
        var reached: [(address: String, ms: Int)] = []
        await withTaskGroup(of: (String, Int?).self) { group in
            var pending = targets.makeIterator()
            for _ in 0..<scanParallel {
                guard let address = pending.next() else { break }
                group.addTask { (address, await self.probe.connectMs(address, timeout: scanConnectTimeout)) }
            }
            for await (address, ms) in group {
                progress()
                if let ms { reached.append((address, ms)) }
                if let next = pending.next() {
                    group.addTask { (next, await self.probe.connectMs(next, timeout: scanConnectTimeout)) }
                }
            }
        }
        return reached
    }

    /// 列表里测得最快的能用的记成自动优选的；一个都不能用时留着原来的
    private func pickBest() {
        guard let fastest = addresses.compactMap({ address in results[address].flatMap(\.handshakeMs).map { (address, $0) } }).min(by: { $0.1 < $1.1 }) else { return }
        keepBest(fastest.0)
    }

    /// 自动优选用 address，记在本机
    private func keepBest(_ address: String) {
        defaults.set(address, forKey: bestKey)
        best = address
    }

    private func saveNodes(_ list: [String]) {
        defaults.set(list.joined(separator: ","), forKey: nodesKey)
        addresses = list
    }
}

private extension StepResult {
    /// 握完了手时连接加握手用了多久
    var handshakeMs: Int? {
        if case .handshaken(let ms, _) = self { return ms }
        return nil
    }
}
