import Foundation
import os
import SeekXTLS

/* 调 Rust 写的连接库（ios/SeekXTLS）：免代理直连和 iOS 16 上经 App 代理的请求、一步步测连接。库在自己的线程上做事，做完调回这里，这里转成 Swift 的异步调用 */

/// 直连握手被站点拒了：Cloudflare 换了 ECH 公钥。这次握手停在发出请求之前，换上新公钥再发不会重复
nonisolated struct EchRejected: Error {}

/// 连接库的客户端：免代理直连（`direct`）或者经 App 代理（`through`），证书照系统的信任校验；不跟着跳转、不存 Cookie、不用缓存。
/// 连接按域名留着接着用，放掉时还没做完的请求照常做完
nonisolated final class LibraryClient: @unchecked Sendable {
    private let client: OpaquePointer

    private init(_ client: OpaquePointer) {
        self.client = client
    }

    /// 直连：所有请求都连 node 这个 Cloudflare 节点，握手用 keys 这份 ECH 公钥把域名加密；节点不是 IP 地址、公钥读不出来时为 nil。
    /// timeout 是连接、发正文、收回复时没有动静最多等多久
    static func direct(node: String, keys: Data, timeout: TimeInterval) -> LibraryClient? {
        var failure = SeekxFailure.none
        let made = keys.withUnsafeBytes { bytes in
            seekx_client_new(node, bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count, UInt32(timeout * 1000), &failure)
        }
        return made.map(LibraryClient.init) ?? failed("建直连客户端", failure)
    }

    /// 经 App 代理 server，域名交给代理；代理地址用不了时为 nil。timeout 是连接、发正文、收回复时没有动静最多等多久
    static func through(_ server: ProxyServer, timeout: TimeInterval) -> LibraryClient? {
        var failure = SeekxFailure.none
        let route: SeekxRoute = server.kind == .http ? .httpProxy : .socksProxy
        let made = seekx_client_new_proxy(route.rawValue, server.host, UInt16(clamping: server.port), server.username, server.password, UInt32(timeout * 1000), &failure)
        return made.map(LibraryClient.init) ?? failed("建经 App 代理的客户端", failure)
    }

    private static func failed(_ what: String, _ failure: SeekxFailure) -> LibraryClient? {
        Diagnostics.failed(what, URLError(failure.code, detail: nil))
        return nil
    }

    deinit {
        seekx_client_free(client)
    }

    /// 发一个请求，收回站点的回复。连不上、握手失败时抛出 URLError（和系统网络库的一样处理），直连时公钥被拒抛出 `EchRejected`；
    /// 所在的任务取消时停下，抛出 `.cancelled` 的 URLError
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let url = request.url else { throw URLError(.badURL) }
        let running = RunningCall()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let context = Unmanaged.passRetained(ResponseWaiter(url: url, continuation: continuation)).toOpaque()
                let call = CRequest(request).withPointer { seekx_send(client, $0, context, deliverResponse) }
                running.started(call)
            }
        } onCancel: {
            running.cancel()
        }
    }
}

/// 一步步测连接时怎么连，见 `seekx_tls.h` 的 `SeekxProbe`
nonisolated struct ProbePlan: Sendable {
    let host: String
    let route: SeekxRoute
    /// 直连时是节点，经代理时是代理的地址，照系统网络时是系统设的 HTTP 代理
    var address: String?
    var port: UInt16 = 0
    var username: String?
    var password: String?
    var keys = Data()
    /// 请求首页时带的头
    var headers: [(String, String)] = []
    let last: SeekxStep
    let timeout: TimeInterval
}

/// 测出来的一步：address 是系统 DNS 给的地址，status 是首页的状态码，encrypted 是握手时域名用 ECH 加密了
nonisolated struct ProbeStep: Sendable {
    let step: SeekxStep
    let failure: SeekxFailure
    let ms: Int
    let status: Int
    let encrypted: Bool
    let address: String?
}

/// 照 plan 一步步测，返回走到的每一步（没通的那步之后不再测）；所在的任务取消时停下，抛出 CancellationError
nonisolated func probeConnection(_ plan: ProbePlan) async throws -> [ProbeStep] {
    let running = RunningCall()
    let steps = await withTaskCancellationHandler {
        await withCheckedContinuation { continuation in
            let context = Unmanaged.passRetained(ProbeWaiter(continuation: continuation)).toOpaque()
            let call = CProbe(plan).withPointer { seekx_probe($0, context, deliverSteps) }
            running.started(call)
        }
    } onCancel: {
        running.cancel()
    }
    try Task.checkCancellation()
    return steps
}

/// 等一个请求的回复
nonisolated private final class ResponseWaiter {
    let url: URL
    let continuation: CheckedContinuation<(Data, HTTPURLResponse), Error>

    init(url: URL, continuation: CheckedContinuation<(Data, HTTPURLResponse), Error>) {
        self.url = url
        self.continuation = continuation
    }
}

/// 等一次测试的结果
nonisolated private final class ProbeWaiter {
    let continuation: CheckedContinuation<[ProbeStep], Never>

    init(continuation: CheckedContinuation<[ProbeStep], Never>) {
        self.continuation = continuation
    }
}

/// 请求做完时库调这里：把回复复制出来交给等着的那一边
nonisolated private let deliverResponse: SeekxResponded = { context, response, failure, detail in
    guard let context else { return }
    let waiter = Unmanaged<ResponseWaiter>.fromOpaque(context).takeRetainedValue()
    guard let reply = response?.pointee else {
        if failure == .echRejected {
            waiter.continuation.resume(throwing: EchRejected())
        } else {
            waiter.continuation.resume(throwing: URLError(failure.code, url: waiter.url, detail: detail.map { String(cString: $0) }))
        }
        return
    }
    let pairs = (0..<reply.header_count).map { index in
        (String(cString: reply.headers[index].name), String(cString: reply.headers[index].value))
    }
    let body = reply.body_length > 0 ? Data(bytes: reply.body, count: reply.body_length) : Data()
    guard let response = HTTPURLResponse(url: waiter.url, statusCode: Int(reply.status), httpVersion: nil, headerFields: headerFields(pairs)) else {
        waiter.continuation.resume(throwing: URLError(.badServerResponse, url: waiter.url, detail: nil))
        return
    }
    waiter.continuation.resume(returning: (body, response))
}

/// 测完时库调这里
nonisolated private let deliverSteps: SeekxProbed = { context, steps, count in
    guard let context else { return }
    let waiter = Unmanaged<ProbeWaiter>.fromOpaque(context).takeRetainedValue()
    let results = (0..<count).map { index in
        let step = steps![index]
        return ProbeStep(step: step.step, failure: step.failure, ms: Int(step.ms), status: Int(step.status), encrypted: step.encrypted, address: step.address.map { String(cString: $0) })
    }
    waiter.continuation.resume(returning: results)
}

/// 回复头交给系统的 HTTPURLResponse：名字写成系统的样子（Set-Cookie 这样，HTTP/2 给的是小写），同名的几个用逗号连成一个，和系统网络库给的一样
nonisolated private func headerFields(_ pairs: [(String, String)]) -> [String: String] {
    var fields: [String: String] = [:]
    for (name, value) in pairs {
        let name = name.split(separator: "-", omittingEmptySubsequences: false).map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }.joined(separator: "-")
        fields[name] = fields[name].map { "\($0), \(value)" } ?? value
    }
    return fields
}

/// 一次调用的编号和取消：取消可能在库给出编号之前就来，先记下，拿到编号时马上取消
nonisolated private final class RunningCall: Sendable {
    private let state = OSAllocatedUnfairLock<(call: UInt64?, cancelled: Bool)>(initialState: (nil, false))

    func started(_ call: UInt64) {
        let cancelled = state.withLock { state -> Bool in
            state.call = call
            return state.cancelled
        }
        if cancelled { seekx_cancel(call) }
    }

    func cancel() {
        let call = state.withLock { state -> UInt64? in
            state.cancelled = true
            return state.call
        }
        if let call { seekx_cancel(call) }
    }
}

/// 交给库的字符串都复制一份，调用结束后放掉（库在调用返回前就复制好了）
nonisolated private final class CStrings {
    private var owned: [UnsafeMutablePointer<CChar>] = []

    func copy(_ text: String) -> UnsafePointer<CChar> {
        let pointer = strdup(text)!
        owned.append(pointer)
        return UnsafePointer(pointer)
    }

    func copy(ifAny text: String?) -> UnsafePointer<CChar>? {
        text.map { copy($0) }
    }

    func headers(_ pairs: [(String, String)]) -> [SeekxHeader] {
        pairs.map { SeekxHeader(name: copy($0.0), value: copy($0.1)) }
    }

    deinit {
        owned.forEach { free($0) }
    }
}

/// 一个请求写成库要的样子
nonisolated private struct CRequest {
    let method: String
    let url: String
    let headers: [(String, String)]
    let body: Data

    init(_ request: URLRequest) {
        method = request.httpMethod ?? "GET"
        url = request.url?.absoluteString ?? ""
        headers = (request.allHTTPHeaderFields ?? [:]).map { ($0.key, $0.value) }
        body = request.httpBody ?? Data()
    }

    /// 交给 use 的指针只在 use 里有效
    func withPointer<T>(_ use: (UnsafePointer<SeekxRequest>) -> T) -> T {
        let strings = CStrings()
        let headers = strings.headers(self.headers)
        return withExtendedLifetime(strings) {
            headers.withUnsafeBufferPointer { headerList in
                body.withUnsafeBytes { bytes in
                    var request = SeekxRequest(
                        method: strings.copy(method),
                        url: strings.copy(url),
                        headers: headerList.baseAddress,
                        header_count: headerList.count,
                        body: bytes.bindMemory(to: UInt8.self).baseAddress,
                        body_length: bytes.count
                    )
                    return withUnsafePointer(to: &request, use)
                }
            }
        }
    }
}

/// 一次测试写成库要的样子
nonisolated private struct CProbe {
    let plan: ProbePlan

    init(_ plan: ProbePlan) {
        self.plan = plan
    }

    /// 交给 use 的指针只在 use 里有效
    func withPointer<T>(_ use: (UnsafePointer<SeekxProbe>) -> T) -> T {
        let strings = CStrings()
        let headers = strings.headers(plan.headers)
        return withExtendedLifetime(strings) {
            headers.withUnsafeBufferPointer { headerList in
                plan.keys.withUnsafeBytes { keys in
                    var probe = SeekxProbe(
                        host: strings.copy(plan.host),
                        route: plan.route,
                        address: strings.copy(ifAny: plan.address),
                        port: plan.port,
                        username: strings.copy(ifAny: plan.username),
                        password: strings.copy(ifAny: plan.password),
                        ech: keys.bindMemory(to: UInt8.self).baseAddress,
                        ech_length: keys.count,
                        headers: headerList.baseAddress,
                        header_count: headerList.count,
                        last: plan.last,
                        timeout_ms: UInt32(plan.timeout * 1000)
                    )
                    return withUnsafePointer(to: &probe, use)
                }
            }
        }
    }
}

nonisolated extension SeekxFailure {
    /// 连不上、握手失败时对应的系统网络错误，界面和日志照系统网络库的一样处理
    var code: URLError.Code {
        switch self {
        case .cancelled: .cancelled
        case .timeout: .timedOut
        case .refused, .unreachable, .notConnected: .cannotConnectToHost
        case .reset, .closed: .networkConnectionLost
        case .notResolved: .cannotFindHost
        case .certificate: .serverCertificateUntrusted
        case .echRejected, .echUnusable: .secureConnectionFailed
        case .none, .proxyRefused, .proxyAuth, .other: .unknown
        }
    }
}

nonisolated extension URLError {
    /// 自己发请求出的错：detail 是出错的经过，写进说明给日志看
    init(_ code: URLError.Code, url: URL? = nil, detail: String?) {
        var info: [String: Any] = [:]
        if let url { info[NSURLErrorFailingURLErrorKey] = url }
        if let detail { info[NSLocalizedDescriptionKey] = detail }
        self.init(code, userInfo: info)
    }
}
