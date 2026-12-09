import Foundation
import Network
import os

/// 系统网络库自己往请求里加、直连时要照样带上的头：语言和压缩格式
nonisolated private let addedHeaderNames = ["Accept-Language", "Accept-Encoding"]

/// 用系统的网络库发请求，照系统网络连；proxy 不为 nil 时经这个 App 代理。每个请求只发一次：不跟着跳转（交回跳转的回复）、
/// 不存 Cookie、不用缓存，这些由用的地方自己管。顺带记下系统自己往请求里加的语言和压缩格式（`addedHeaders`），直连的请求照样带上
final class SystemTransport {
    private let session: URLSession
    private let events = SessionEvents()

    init(proxy: ProxyServer?) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = siteRequestTimeout
        if let proxy { configuration.proxyConfigurations = [proxy.configuration] }
        session = URLSession(configuration: configuration, delegate: events, delegateQueue: nil)
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }

    /// 系统往上一个发完的请求里加的语言和压缩格式，还没发过请求时为空
    var addedHeaders: [String: String] {
        events.addedHeaders
    }

    /// 不再用：发着的请求照常发完
    func close() {
        session.finishTasksAndInvalidate()
    }
}

/// 连接上的事：跳转都不跟（交回跳转的回复）；请求发完时从统计里读出系统实际发出的请求头
nonisolated private final class SessionEvents: NSObject, URLSessionTaskDelegate, Sendable {
    private let added = OSAllocatedUnfairLock<[String: String]>(initialState: [:])

    var addedHeaders: [String: String] {
        added.withLock { $0 }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
        nil
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let sent = metrics.transactionMetrics.last?.request.allHTTPHeaderFields else { return }
        let headers = sent.filter { name, _ in addedHeaderNames.contains { $0.caseInsensitiveCompare(name) == .orderedSame } }
        if !headers.isEmpty { added.withLock { $0 = headers } }
    }
}
