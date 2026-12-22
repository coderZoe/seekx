@_spi(SiteAccess) import SeekXCore
import UIKit
import WebKit

/// 网页里给登录组件回话用的对象名，也是转给 app 的消息名
private let bridge = "SeekXTelegram"

/// 绑 Telegram 时，登录组件在 `telegramPageTimeout` 内没把授权页交出来
private let telegramUnreachable = "连不上 Telegram，请检查网络后再试"

/// 一次取 Telegram 授权的结果：拿到了授权数据，或者用户关掉了授权页
enum TelegramAuth {
    case granted(String)
    case closed
}

/// 照网页取 Telegram 授权：在隐藏的站点网页里加载 Telegram 登录组件，组件弹出的 Telegram 授权页交给界面显示（onPage），
/// 用户在里面登录、到 Telegram 里确认、同意以后拿到授权数据；授权页里打开 Telegram app 的链接交给系统。取一次建一个，用完就扔。
/// 网页在临时网页数据里，开始前放进账号的 Cookie，拿到授权时把网页里 Cookie 的变化合回账号
final class TelegramAuthorization: NSObject, WKUIDelegate, WKNavigationDelegate, WKScriptMessageHandler {
    /// 要给用户看的授权页换了：交出来时是它，收起时为 nil
    var onPage: (WKWebView?) -> Void = { _ in }

    private let webViews: WebViews
    private let pacer: RequestPacer
    private var host: WKWebView?
    private var hostNavigation: SiteNavigation?
    private var page: WKWebView?
    /// 这一次的结果，还没有时为 nil
    private var outcome: Result<TelegramAuth, Error>?
    private var waiting: CheckedContinuation<TelegramAuth, Error>?
    private var timeout: Task<Void, Never>?

    init(webViews: WebViews, pacer: RequestPacer) {
        self.webViews = webViews
        self.pacer = pacer
    }

    /// 用 botId 以 cookies 这个账号的身份取一次授权：组件没拿到授权时抛出带网页原话的 `SiteRefusal`，站点网页没打开时抛出带原因的错误；
    /// 授权页 `telegramPageTimeout` 内没交给用户时抛出连不上 Telegram，交出来以后等用户操作，不计时
    func run(_ botId: String, as cookies: any CookieStorage) async throws -> TelegramAuth {
        guard let settingPage = URL(string: NodeSeek.settingPage.url) else { throw DataError.site(networkTrouble) }
        try await webViews.ensureSiteReachable(pagesBlockedTelegram)
        try await pacer.acquire(SiteWork.current, page: true)
        defer { stop() }
        let before = cookies.cookies.filter(\.isSite)
        let store = await webViews.temporaryStore(carrying: before)
        let view = webViews.site(store)
        view.configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        view.configuration.userContentController.add(WeakHandler(self), name: bridge)
        view.uiDelegate = self
        let navigation = SiteNavigation()
        var started = false
        navigation.onFinished = { [weak self] view in
            guard !started else { return }
            started = true
            view.evaluateJavaScript(Self.bridgeScript + NodeSeek.telegramAuthScript(bridge: bridge, botId: botId)) { _, error in
                if error != nil { self?.finish(.failure(SiteRefusal(NodeSeek.telegramBindFailed))) }
            }
        }
        navigation.onLoadFailed = { [weak self] reason in self?.finish(.failure(DataError.site(reason))) }
        navigation.onGone = { [weak self] in self?.finish(.failure(DataError.site(pageGoneMessage))) }
        view.navigationDelegate = navigation
        host = view
        hostNavigation = navigation
        let result = try await withCheckedThrowingContinuation { continuation in
            if let outcome {
                continuation.resume(with: outcome)
                return
            }
            waiting = continuation
            timeout = Task { [weak self] in
                try? await Task.sleep(for: telegramPageTimeout)
                guard !Task.isCancelled else { return }
                self?.finish(.failure(DataError.site(telegramUnreachable)))
            }
            view.load(URLRequest(url: settingPage))
        }
        if case .granted = result {
            let after = await webViews.siteCookies(in: store)
            cookies.update { $0.applying(from: before, to: after, at: .now) }
        }
        return result
    }

    /// 不要了：用户关掉了授权页，或者离开了绑定的页面
    func close() {
        finish(.success(.closed))
    }

    /// 网页里的回话对象：组件拿到授权数据时调 done，没拿到时调 failed，都转给 app
    private static let bridgeScript = """
        window.\(bridge) = {
            done: (data) => window.webkit.messageHandlers.\(bridge).postMessage({ done: data }),
            failed: () => window.webkit.messageHandlers.\(bridge).postMessage({ failed: true })
        };
        """

    private func finish(_ result: Result<TelegramAuth, Error>) {
        guard outcome == nil else { return }
        outcome = result
        waiting?.resume(with: result)
        waiting = nil
    }

    /// 收拾掉站点网页和授权页
    private func stop() {
        timeout?.cancel()
        timeout = nil
        host?.configuration.userContentController.removeScriptMessageHandler(forName: bridge)
        host?.stopLoading()
        host = nil
        hostNavigation = nil
        show(nil)
    }

    private func show(_ next: WKWebView?) {
        page?.stopLoading()
        page = next
        onPage(next)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        if let data = body["done"] as? String {
            finish(.success(.granted(data)))
        } else {
            finish(.failure(SiteRefusal(NodeSeek.telegramBindFailed)))
        }
    }

    /// 组件用 window.open 打开的 Telegram 授权页放进新的网页交给界面，用给的设置建，授权页才能把结果交回组件
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let popup = WKWebView(frame: .zero, configuration: configuration)
        popup.uiDelegate = self
        popup.navigationDelegate = self
        timeout?.cancel()
        show(popup)
        return popup
    }

    /// 授权页关掉自己时收起
    func webViewDidClose(_ webView: WKWebView) {
        if webView === page { show(nil) }
    }

    /// 授权页里网址以外的链接（比如打开 Telegram app 的 tg:）交给系统打开
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, let scheme = url.scheme?.lowercased(), !["http", "https", "about", "blob", "data"].contains(scheme) else {
            return .allow
        }
        if !(await UIApplication.shared.open(url)) { Diagnostics.failed("打开 Telegram 的链接", URLError(.unsupportedURL)) }
        return .cancel
    }
}
