@_spi(SiteAccess) import SeekXCore
import Foundation
import WebKit

/// 打开站点网页由用户自己操作的两种情况
public enum WebSignIn: Sendable {
    /// 站点自己的登录页，app 里的几种登录都走不通时用，网页上有的登录方式都能用
    case signIn
    case register

    var url: String {
        switch self {
        case .signIn: NodeSeek.loginUrl
        case .register: NodeSeek.registerUrl
        }
    }
}

/// 站点的登录或注册网页，在只属于它的临时网页数据（只在内存里）上，view 放进界面由用户自己操作：网页开始加载时本地存储里放进 seed 这两种令牌，像登录过这个账号的浏览器；
/// 页面加载完读到登录信息，就连同站点的 Cookie 和网页里的令牌交给 onLoggedIn 一次，打开时没加载出来调 onFailed（给用户看的原因），网页意外退出时调 onGone，从界面移除之后调用 destroy；没登录成时什么都不留下
public final class WebSignInPage {
    public let view: WKWebView
    private let navigation = SiteNavigation()
    private var reported = false
    /// 加载出来过：之后点的链接没打开时还留在现在这一页，用户可以再点
    private var opened = false
    private var loading: Task<Void, Never>?

    init(webViews: WebViews, pacer: RequestPacer, way: WebSignIn, seed: SiteTokens, onLoggedIn: @escaping (MyAccount, [SiteCookie], SiteTokens) async -> Void, onFailed: @escaping (String) -> Void, onGone: @escaping () -> Void) {
        let store = WKWebsiteDataStore.nonPersistent()
        view = webViews.site(store)
        if let script = NodeSeek.seedPageTokensScript(seed) {
            view.configuration.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        navigation.onGone = onGone
        navigation.onLoadFailed = { [weak self] reason in
            if self?.opened == false { onFailed(reason) }
        }
        navigation.onFinished = { [weak self] view in
            guard let self else { return }
            opened = true
            guard !reported else { return }
            Task {
                let json = try? await view.evaluateJavaScript("JSON.stringify(\(NodeSeek.accountScript))") as? String
                guard !self.reported, let json, let account = NodeSeek.parseAccount(json) else { return }
                self.reported = true
                let tokens = try? await view.evaluateJavaScript("JSON.stringify(\(NodeSeek.pageTokensScript))") as? String
                await onLoggedIn(account, await webViews.siteCookies(in: store), NodeSeek.parsePageTokens(tokens ?? "{}"))
            }
        }
        view.navigationDelegate = navigation
        let url = URL(string: way.url)!
        loading = Task { [view] in
            try? await pacer.acquire(SiteWork.current, page: true)
            guard !Task.isCancelled else { return }
            view.load(URLRequest(url: url))
        }
    }

    /// 从界面移除以后调：还没领到名额的加载不再发出
    public func destroy() {
        loading?.cancel()
        view.stopLoading()
        view.navigationDelegate = nil
    }
}
