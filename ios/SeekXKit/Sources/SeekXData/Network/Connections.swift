import Foundation
import Network

/// app 的请求走哪条路
enum Route: Equatable {
    /// 免代理直连：被拦的站点连 Cloudflare 节点 node，握手用 ECH 加密域名，别的照系统网络
    case direct(node: String)
    /// 都经 App 代理
    case proxy(ProxyServer)
    /// 照系统网络，手机设了代理时经过它
    case system
}

/// app 的请求怎么连出去，由 `NetworkConfig` 用 `switchTo` 定：直连时要直连的站点交给 `DirectConnection`，走 App 代理时都经代理，别的照系统网络。
/// 每个请求只发一次：不跟着跳转（交回跳转的回复）、不存 Cookie、不用缓存，这些由用的地方自己管。换了路以后发的请求照新的走，
/// 之后建的网页用新的 `webProxies`
final class Connections {
    /// 照系统网络发
    let system = SystemTransport()
    let direct: DirectConnection
    /// 经连接库发的请求照样带上的、系统网络库平时自己加的头
    private let headers = LibraryHeaders()
    private var proxy: Transport?

    /// 现在走的路
    private(set) var route = Route.system

    init() {
        direct = DirectConnection(system: system, headers: headers)
    }

    /// 换成 next 这条路；和现在一样时不动，不然经代理的连接会被白白换掉、已建好的连接也没了
    func switchTo(_ next: Route) {
        guard next != route else { return }
        route = next
        if case .direct(let node) = next { direct.node = node } else { direct.node = nil }
        openProxy()
    }

    /// 手机换了网络：留着的连接还在原来的网络上，之后的请求建新的；照系统网络连的由系统自己换
    func networkChanged() {
        direct.networkChanged()
        openProxy()
    }

    /// 发一个请求，收回回复：直连时要直连的站点直连，走 App 代理时经代理，别的照系统网络
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        if direct.node != nil, isDirectHost(request.url?.host()) { return try await direct.send(request) }
        return try await (proxy ?? system).send(request)
    }

    /// 网页和原生请求走不走同一条路：直连只管原生请求，网页照系统网络连；走 App 代理时，iOS 17 起网页也经它，更早的系统给网页设不了代理
    var pagesFollowRoute: Bool {
        switch route {
        case .system: true
        case .direct: false
        case .proxy: if #available(iOS 17, *) { true } else { false }
        }
    }

    /// 网页用的代理：走 App 代理时是它，别的时候没有（直连时网页照系统网络连）
    @available(iOS 17, *)
    var webProxies: [ProxyConfiguration] {
        route.server.map { [$0.configuration] } ?? []
    }

    /// 照现在的路准备好经 App 代理的那一条，原来的不再用
    private func openProxy() {
        proxy?.close()
        proxy = route.server.map(proxyTransport)
    }

    /// 经 App 代理 server 发请求的路：iOS 17 起系统网络库带得了用户名密码走 HTTP、SOCKS5 代理，更早的交给连接库
    private func proxyTransport(_ server: ProxyServer) -> Transport {
        if #available(iOS 17, *) { return SystemTransport(through: server) }
        return LibraryProxy(server, headers: headers)
    }
}

/// 经 App 代理、由连接库（Rust）发的请求，请求头照系统网络库补上语言和压缩格式
private final class LibraryProxy: Transport {
    private let client: LibraryClient?
    private let headers: LibraryHeaders

    init(_ server: ProxyServer, headers: LibraryHeaders) {
        client = LibraryClient.through(server, timeout: siteRequestTimeout)
        self.headers = headers
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let client else { throw URLError(.cannotConnectToHost, url: request.url, detail: "代理地址用不了") }
        return try await client.send(headers.complete(request))
    }

    /// 客户端放掉时还没做完的请求照常做完
    func close() {}
}

private extension Route {
    /// 走 App 代理时的代理
    var server: ProxyServer? {
        if case .proxy(let server) = self { return server }
        return nil
    }
}
