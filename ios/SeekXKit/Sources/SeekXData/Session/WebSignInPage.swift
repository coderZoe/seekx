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

/// 站点的登录或注册网页，在这次登录自己的访问（session，网页数据只在内存里）上，view 放进界面由用户自己操作：页面加载完读到登录信息就交给 onLoggedIn 一次，
/// 网页意外退出时调 onGone，从界面移除之后调用 destroy；没登录成时这次登录的东西都不留下
public final class WebSignInPage {
    public let view: WKWebView
    private let session: WebSession
    private let navigation = SiteNavigation()
    private var reported = false
    private var loading: Task<Void, Never>?

    init(webViews: WebViews, pacer: RequestPacer, way: WebSignIn, session: WebSession, onLoggedIn: @escaping (MyAccount) async -> Void, onGone: @escaping () -> Void) {
        self.session = session
        view = webViews.site(session.store)
        navigation.onGone = onGone
        navigation.onFinished = { [weak self] view in
            guard let self, !reported else { return }
            Task {
                let json = try? await view.evaluateJavaScript("JSON.stringify(\(NodeSeek.accountScript))") as? String
                guard !self.reported, let json, let account = NodeSeek.parseAccount(json) else { return }
                self.reported = true
                await onLoggedIn(account)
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

    /// 从界面移除以后调：还没领到名额的加载不再发出，关掉这次登录的访问
    public func destroy() {
        loading?.cancel()
        view.stopLoading()
        view.navigationDelegate = nil
        session.close()
    }
}
