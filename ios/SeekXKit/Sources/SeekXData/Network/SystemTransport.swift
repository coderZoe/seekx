import Foundation
import Network
import os

/// 发请求的一条路：每个请求只发一次，不跟着跳转（交回跳转的回复）、不存 Cookie、不用缓存，这些由用的地方自己管。
/// 还没连上就超时、断开的报 `cannotConnectToHost`，和发出去以后没等到回话的（`timedOut`、`networkConnectionLost`）分开
protocol Transport: AnyObject {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)

    /// 不再用：发着的请求照常发完
    func close()
}

/// 用系统的网络库发请求：照系统网络连，或者经 App 代理（iOS 17 起系统才能带用户名密码走 HTTP、SOCKS5 代理）
final class SystemTransport: Transport {
    private let session: URLSession

    /// 照系统网络连
    convenience init() {
        self.init { _ in }
    }

    /// 经 App 代理 server
    @available(iOS 17, *)
    convenience init(through server: ProxyServer) {
        self.init { $0.proxyConfigurations = [server.configuration] }
    }

    private init(route: (URLSessionConfiguration) -> Void) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = siteRequestTimeout
        route(configuration)
        session = URLSession(configuration: configuration)
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let progress = RequestProgress()
        do {
            let (data, response) = try await session.data(for: request, delegate: progress)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            return (data, http)
        } catch let error as URLError where (error.code == .timedOut || error.code == .networkConnectionLost) && progress.neverSent {
            throw URLError(.cannotConnectToHost, url: request.url, detail: "没连上：\(error.localizedDescription)")
        }
    }

    func close() {
        session.finishTasksAndInvalidate()
    }
}

/// 盯着一个请求：跳转不跟，交回跳转的回复；结束时看它有没有开始往外发
nonisolated private final class RequestProgress: NSObject, URLSessionTaskDelegate, Sendable {
    private let state = OSAllocatedUnfairLock(initialState: false)

    /// 没开始往外发就结束了，说明没连上
    var neverSent: Bool { state.withLock { $0 } }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        let never = metrics.transactionMetrics.allSatisfy { $0.requestStartDate == nil }
        state.withLock { $0 = never }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}
