@_spi(SiteAccess) import SeekXCore
import SeekXTLS
import UIKit
import WebKit

/// 建 app 里的网页：都用只在内存里的临时网页数据，用完跟着网页一起消失；深浅色照所在的窗口（app 的外观设置）。
/// iOS 的网页不让第三方 app 用站点的 Service Worker（只有声明了"app 绑定域名"的才能用），不用另外拦
final class WebViews {
    private let connections: Connections
    private var probe: WKWebView?
    private var cachedUserAgent: String?

    init(connections: Connections) {
        self.connections = connections
    }

    /// 站点网页连不连得上站点：网页和原生请求不走同一条路时（直连；iOS 17 之前走 App 代理），照网页会走的路试连一次（系统 DNS 给的地址、443 端口）。
    /// 国内系统 DNS 给的多是被污染的地址，常常不回应，不先试的话网页要干等到加载超时；走同一条路时原生请求连得上网页就连得上，不用试
    func reachesSite() async -> Bool {
        guard !connections.pagesFollowRoute else { return true }
        let plan = ProbePlan(host: NodeSeek.host, route: .system, last: .tcp, timeout: sitePageReachTimeout)
        guard let last = try? await probeConnection(plan).last else { return false }
        return last.step == .tcp && last.failure == SeekxFailure.none
    }

    /// 要在后台打开站点网页之前调用：连不上站点时抛出带 blocked 的说明，见 `reachesSite`
    func ensureSiteReachable(_ blocked: String) async throws {
        if !(await reachesSite()) { throw DataError.site(blocked) }
    }

    /// 一套临时网页数据，只在内存里，里面放好 cookies
    func temporaryStore(carrying cookies: [SiteCookie]) async -> WKWebsiteDataStore {
        let store = WKWebsiteDataStore.nonPersistent()
        for cookie in cookies.compactMap(\.httpCookie) {
            await store.httpCookieStore.setCookie(cookie)
        }
        return store
    }

    /// store 里站点的 Cookie
    func siteCookies(in store: WKWebsiteDataStore) async -> [SiteCookie] {
        await store.httpCookieStore.allCookies().map(SiteCookie.init).filter(\.isSite)
    }

    /// 访问站点用的，在 store 这套网页数据上，开脚本。网页照现在走的路连：走 App 代理时经它（iOS 17 起才设得了），
    /// 别的时候照系统网络（直连只管原生请求）。代理每次建网页时照现在的设，WebKit 自己比较，没变时什么都不做
    func site(_ store: WKWebsiteDataStore) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        if #available(iOS 17, *) { store.proxyConfigurations = connections.webProxies }
        configuration.websiteDataStore = store
        return WKWebView(frame: .zero, configuration: configuration)
    }

    /// 网页自己的浏览器标识，原生请求也带它：Cloudflare 发的通行 Cookie 认浏览器标识，两边要一样
    func userAgent() async throws -> String {
        if let cachedUserAgent { return cachedUserAgent }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let view = probe ?? WKWebView(frame: .zero, configuration: configuration)
        probe = view
        guard let agent = try await view.evaluateJavaScript("navigator.userAgent") as? String else { throw URLError(.cannotParseResponse) }
        probe = nil
        cachedUserAgent = agent
        return agent
    }
}

/// 站点网页的页面事件：每次整页的回复调 onMainResponse，加载完调 onFinished；页面没加载出来时调 onLoadFailed（给用户看的原因），网页的进程退出时调 onGone。
/// 站点把整页跳去禁止扫描的提醒页也算没加载出来，原因是站点的原话，跳过去的那一页不打开
final class SiteNavigation: NSObject, WKNavigationDelegate {
    var onMainResponse: (HTTPURLResponse) -> Void = { _ in }
    var onFinished: (WKWebView) -> Void = { _ in }
    var onLoadFailed: (String) -> Void = { _ in }
    var onGone: () -> Void = {}
    /// 只放验证框的页面不让框上的链接把整页跳走
    var keepsPage = false

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard action.targetFrame?.isMainFrame ?? false else { return .allow }
        if NodeSeek.scanBlocked(action.request.url?.absoluteString) != nil {
            onLoadFailed(NodeSeek.scanWarning)
            return .cancel
        }
        if keepsPage, webView.url != nil, action.navigationType == .linkActivated { return .cancel }
        return .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if response.isForMainFrame, let http = response.response as? HTTPURLResponse { onMainResponse(http) }
        return response.canShowMIMEType ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onFinished(webView)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        failed(webView, error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failed(webView, error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        onGone()
    }

    /// 整页没加载出来；自己取消的（跳去提醒页时）不算
    private func failed(_ webView: WKWebView, _ error: Error) {
        let error = error as NSError
        if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return }
        if let url = webView.url { Diagnostics.networkFailed(Diagnostics.place(of: url), "网页没加载出来：\(error.localizedDescription)（\(error.code)）") }
        onLoadFailed(networkTrouble)
    }
}
