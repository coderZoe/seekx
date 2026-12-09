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
    let system = SystemTransport(proxy: nil)
    let direct: DirectConnection
    private var proxy: SystemTransport?

    /// 现在走的路
    private(set) var route = Route.system

    init() {
        direct = DirectConnection(system: system)
    }

    /// 换成 next 这条路；和现在一样时不动，不然经代理的连接会被白白换掉、已建好的连接也没了
    func switchTo(_ next: Route) {
        guard next != route else { return }
        route = next
        if case .direct(let node) = next { direct.node = node } else { direct.node = nil }
        proxy?.close()
        proxy = next.server.map { SystemTransport(proxy: $0) }
    }

    /// 发一个请求，收回回复：直连时要直连的站点直连，走 App 代理时经代理，别的照系统网络
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        if direct.node != nil, isDirectHost(request.url?.host()) { return try await direct.send(request) }
        return try await (proxy ?? system).send(request)
    }

    /// 网页用的代理：走 App 代理时是它，别的时候没有（直连时网页照系统网络连）
    var webProxies: [ProxyConfiguration] {
        route.server.map { [$0.configuration] } ?? []
    }
}

private extension Route {
    /// 走 App 代理时的代理
    var server: ProxyServer? {
        if case .proxy(let server) = self { return server }
        return nil
    }
}
