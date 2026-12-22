@_spi(SiteAccess) import SeekXCore
import Foundation

/// 自动登录时站点要两步验证码，给用户看的说明
private let needsOtp = "需要输入两步验证码"

/// 自动登录时站点要求这次登录验证邮箱，给用户看的说明
private let needsEmail = "需要验证邮箱"

/// 切换账号的结果
public enum SwitchResult: Equatable, Sendable {
    /// 换过去了
    case switched
    /// 用户取消了人机验证，还是原来的账号
    case cancelled
    /// 自动登录不了，要在登录页登录；note 是要告诉用户的原因，没有时为 nil
    case needsLogin(note: String?)
}

/// 登录：手机上记着的账号和当前是哪一个，登录、切换和退出，各账号记住的密码。每个账号的登录（站点的 Cookie 和站点令牌）存在它的账号记录里（`SessionStore`）。
/// 每次登录都在这次登录自己的访问上进行（`SiteClient.openSignIn`，都只在内存里）：登录成了，才把这次的 Cookie 和令牌连同账号一次记下；
/// 没登录成，这次登录的东西跟着它一起消失，手机上什么都不变
public final class Login {
    private let site: SiteClient
    private let verification: HumanVerification
    private let credentials = CredentialStore()
    private let sessionStore: SessionStore
    private let webViews: WebViews
    private let pacer: RequestPacer
    private let pageInfo: PageInfoReader

    init(site: SiteClient, verification: HumanVerification, sessionStore: SessionStore, webViews: WebViews, pacer: RequestPacer, pageInfo: PageInfoReader) {
        self.site = site
        self.verification = verification
        self.sessionStore = sessionStore
        self.webViews = webViews
        self.pacer = pacer
        self.pageInfo = pageInfo
    }

    /// 登录、退出、换账号时发出，这时用的 Cookie 已经换好
    public func changes() -> AsyncStream<Void> { sessionStore.loginChanged.events() }

    /// 登录着的账号刚失效时发出：站点页面说没登录，或者说登录的是别人
    public func expirations() -> AsyncStream<Void> { sessionStore.expired.events() }

    /// 开始一次登录，用完要调用它的 destroy；uid 是要重新登录的手机上记着的账号，不是时为 nil。
    /// 登录成功后换成这个账号，账号密码这一路登录的再记住或忘掉这个账号的密码（用别的方式时不动），最后调 onLoggedIn
    public func openSignIn(uid: Int?, onLoggedIn: @escaping () -> Void) -> SignIn {
        let session = site.openSignIn()
        return SignIn(
            site: site,
            session: session,
            tokens: verification.openTokens(),
            knownDevice: { [weak self] username in self?.carryDeviceToken(uid: uid, username: username, to: session) }
        ) { [weak self] account, submitted in
            guard let self else { return }
            signedIn(account, cookies: session.cookies.cookies, tokens: session.tokens.current)
            if let submitted {
                let id = account.user.uid
                if submitted.remember { credentials.save(id, submitted.credentials) } else { credentials.clear(id) }
            }
            onLoggedIn()
        }
    }

    /// 站点的登录、注册网页连不连得上站点：网页和原生请求不走同一条路时（直连；iOS 17 之前走 App 代理）网页照手机的网络连，常常连不上，打开之前问一次，见 `WebViews.reachesSite`
    public func webSignInReachable() async -> Bool {
        await webViews.reachesSite()
    }

    /// 打开站点的登录或注册网页由用户自己操作，用完要调用它的 destroy；uid 是要重新登录的手机上记着的账号，不是时为 nil，
    /// 网页开始时放进它存着的令牌，站点认得是同一台设备。登录成功后连同网页里的 Cookie 和令牌换成这个账号再调 onLoggedIn，
    /// 网页打开时没加载出来调 onFailed（给用户看的原因），意外退出时调 onGone
    public func openWebSignIn(_ way: WebSignIn, uid: Int?, onLoggedIn: @escaping () -> Void, onFailed: @escaping (String) -> Void, onGone: @escaping () -> Void) -> WebSignInPage {
        let seed = uid.flatMap(sessionStore.account)?.tokens ?? SiteTokens()
        return WebSignInPage(webViews: webViews, pacer: pacer, way: way, seed: seed, onLoggedIn: { [weak self] account, cookies, tokens in
            self?.signedIn(account, cookies: cookies, tokens: tokens)
            onLoggedIn()
        }, onFailed: onFailed, onGone: onGone)
    }

    /// 换成手机上记着的 uid 这个账号：它的登录没失效时马上换过去；失效了用记住的密码自动登录，要点人机验证时交给 `HumanVerification`，
    /// 要验证码、密码不对、没记住密码、请求没发出去时返回要去登录页
    public func switchTo(_ uid: Int) async -> SwitchResult {
        guard let account = sessionStore.account(uid) else { return .needsLogin(note: nil) }
        guard account.expired else {
            if sessionStore.session.account?.uid != uid { use(uid) }
            return .switched
        }
        return await autoSignIn(uid)
    }

    /// 退出登录：就是从手机上移除当前账号，见 `remove`
    public func logout() {
        guard let uid = sessionStore.session.account?.uid else { return }
        remove(uid)
    }

    /// 从手机上移除记着的 uid 这个账号：删掉它记住的密码，再不再记着它，它的登录跟着一起没了；本机的浏览历史、草稿、账号设置照旧留着。
    /// 是当前账号时换成剩下的第一个，没有了就是没登录。后台带着它的 Cookie 让站点结束这次登录
    public func remove(_ uid: Int) {
        let current = sessionStore.session.account?.uid == uid
        credentials.clear(uid)
        guard let removed = sessionStore.remove(uid) else { return }
        if current {
            site.use(sessionStore.session.account?.uid).close()
            sessionStore.loginChanged.send()
        }
        Task { await endLogin(removed.cookies) }
    }

    /// uid 这个账号记住的账号密码，没有时返回 nil
    public func savedCredentials(_ uid: Int) -> Credentials? {
        credentials.load(uid)
    }

    public func forgetCredentials(_ uid: Int) {
        credentials.clear(uid)
    }

    /// 带着 cookies 让站点结束这次登录，没成功只记日志
    private func endLogin(_ cookies: [SiteCookie]) async {
        let session = site.openInMemory(cookies)
        defer { session.close() }
        do {
            try await SiteWork.run(.prefetch("让站点结束这次登录")) {
                _ = try await site.post(NodeSeek.signOutRequest(), on: session)
            }
        } catch {
            Diagnostics.failed("让站点结束这次登录", error)
        }
    }

    /// 用 uid 记住的账号密码自动登录，登录成了就换成它；站点要两步验证码、要验证邮箱、不让登录、请求没发出去时返回要去登录页
    private func autoSignIn(_ uid: Int) async -> SwitchResult {
        guard let saved = savedCredentials(uid) else { return .needsLogin(note: nil) }
        let signIn = openSignIn(uid: uid) {}
        defer { signIn.destroy() }
        do {
            switch try await signIn.password(username: saved.username, password: saved.password, remember: true) {
            case .done: return .switched
            case .twoFactor: return .needsLogin(note: needsOtp)
            case .email: return .needsLogin(note: needsEmail)
            }
        } catch DataError.verificationCancelled {
            return .cancelled
        } catch {
            return .needsLogin(note: error.userMessage)
        }
    }

    /// 要登录的是手机上记着的账号（名字是 username 的，或者要重新登录的 uid）时，把它上次的设备令牌带到这次登录，站点认得是同一台设备
    private func carryDeviceToken(uid: Int?, username: String, to session: WebSession) {
        let named = sessionStore.accounts.first { $0.user.name?.caseInsensitiveCompare(username) == .orderedSame }?.user.uid
        guard let security = (named ?? uid).flatMap(sessionStore.account)?.tokens.security else { return }
        var carried = session.tokens.current
        carried.security = security
        session.tokens.update(carried)
    }

    /// 换成记着的 uid 这个账号
    private func use(_ uid: Int) {
        sessionStore.select(uid)
        site.use(uid).close()
        sessionStore.loginChanged.send()
    }

    /// 登录成功：account 带着这次登录的 cookies 和 tokens 记下来（原来就记着的换上这次的登录），换成当前账号
    private func signedIn(_ account: MyAccount, cookies: [SiteCookie], tokens: SiteTokens) {
        sessionStore.signIn(account.user, cookies: cookies.filter(\.isSite), tokens: tokens)
        site.use(account.user.uid).close()
        pageInfo.take(account)
        sessionStore.loginChanged.send()
    }
}
