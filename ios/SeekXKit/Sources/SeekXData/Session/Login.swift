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

/// 登录：手机上记着的账号和当前是哪一个，登录、切换和退出，各账号记住的密码。
/// 每次登录都在一套新的网页数据里进行，这次登录的请求都在这一套上由 app 直接发（`SignIn`），登录成功后看是哪个账号，这套就给它。
/// 不能每个账号一套网页数据时（`WebData.separate`，iOS 17 之前）都在默认那套上，同一时间只有当前账号在手机上登录着
public final class Login {
    private let site: SiteClient
    private let webData: WebData
    private let siteTokens: SiteTokenStore
    private let verification: HumanVerification
    private let credentials = CredentialStore()
    private let sessionStore: SessionStore
    private let webViews: WebViews
    private let pacer: RequestPacer
    private let pageInfo: PageInfoReader

    init(
        site: SiteClient,
        webData: WebData,
        siteTokens: SiteTokenStore,
        verification: HumanVerification,
        sessionStore: SessionStore,
        webViews: WebViews,
        pacer: RequestPacer,
        pageInfo: PageInfoReader
    ) {
        self.site = site
        self.webData = webData
        self.siteTokens = siteTokens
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
    /// 登录成功后，账号密码这一路登录的记住或忘掉这个账号的密码（用别的方式时不动），换成这个账号，再调 onLoggedIn
    public func openSignIn(uid: Int?, onLoggedIn: @escaping () -> Void) -> SignIn {
        let session = site.open(webData.create())
        return SignIn(
            site: site,
            session: session,
            tokens: verification.openTokens(),
            knownDevice: { [weak self] username in self?.carryDeviceToken(uid: uid, username: username, to: session) },
            onUnused: { [weak self] in self?.discard(session) }
        ) { [weak self] account, submitted in
            guard let self else { return }
            if let submitted {
                let id = account.user.uid
                if submitted.remember { credentials.save(id, submitted.credentials) } else { credentials.clear(id) }
            }
            signedIn(account, on: session)
            onLoggedIn()
        }
    }

    /// 站点的登录、注册网页连不连得上站点：网页和原生请求不走同一条路时（直连；iOS 17 之前走 App 代理）网页照手机的网络连，常常连不上，打开之前问一次，见 `WebViews.reachesSite`
    public func webSignInReachable() async -> Bool {
        await webViews.reachesSite()
    }

    /// 打开站点的登录或注册网页由用户自己操作，用完要调用它的 destroy；登录成功后换成这个账号再调 onLoggedIn，网页意外退出时调 onGone
    public func openWebSignIn(_ way: WebSignIn, onLoggedIn: @escaping () -> Void, onGone: @escaping () -> Void) -> WebSignInPage {
        let id = webData.create()
        return WebSignInPage(webViews: webViews, pacer: pacer, way: way, webData: id, onUnused: { [weak self] in if let id { self?.webData.discard(id) } }, onLoggedIn: { [weak self] account in
            guard let self else { return }
            signedIn(account, on: site.open(id))
            onLoggedIn()
        }, onGone: onGone)
    }

    /// 换成手机上记着的 uid 这个账号：每个账号一套网页数据、它的登录也没失效时马上换过去；
    /// 否则用记住的密码自动登录，要点人机验证时交给 `HumanVerification`，要验证码、密码不对、没记住密码、请求没发出去时返回要去登录页
    public func switchTo(_ uid: Int) async -> SwitchResult {
        guard let account = sessionStore.account(uid) else { return .needsLogin(note: nil) }
        let current = sessionStore.session.account?.uid == uid
        if !account.expired, current || webData.separate {
            if !current { use(uid, account.webData) }
            return .switched
        }
        return await autoSignIn(uid)
    }

    /// 退出登录：只退当前账号，不再记着它，连同它那套网页数据和记住的密码；本机的浏览历史、草稿、账号设置照旧留着，后台让站点结束这次登录。
    /// 每个账号一套网页数据时马上换成剩下的第一个账号；不能时清掉默认那套的 Cookie，再用记住的密码自动登录剩下的第一个，登录不了就留在没登录
    public func logout() {
        guard let uid = sessionStore.session.account?.uid, let removed = sessionStore.remove(uid, selectNext: webData.separate) else { return }
        let leaving = site.use(site.open(sessionStore.webData))
        if webData.separate { sessionStore.loginChanged.send() }
        Task {
            await endLogin(leaving)
            leaving.close()
            credentials.clear(uid)
            if webData.separate {
                if let own = removed.webData { webData.discard(own) }
            } else {
                await leaving.cookies.clear()
                sessionStore.loginChanged.send()
                if let next = sessionStore.accounts.first { _ = await autoSignIn(next.user.uid) }
            }
        }
    }

    /// 从手机上移除记着的 uid 这个账号：是当前账号时就是 `logout`；别的账号和退出登录一样，不再记着它，连同它那套网页数据和记住的密码，
    /// 后台让站点结束它的登录。不能每个账号一套网页数据时别的账号在手机上没有登录，不用结束
    public func remove(_ uid: Int) {
        if sessionStore.session.account?.uid == uid { return logout() }
        guard let removed = sessionStore.remove(uid, selectNext: false) else { return }
        let own = webData.separate ? removed.webData : nil
        Task {
            if let own {
                let leaving = site.open(own)
                await endLogin(leaving)
                leaving.close()
                webData.discard(own)
            }
            credentials.clear(uid)
        }
    }

    /// uid 这个账号记住的账号密码，没有时返回 nil
    public func savedCredentials(_ uid: Int) -> Credentials? {
        credentials.load(uid)
    }

    public func forgetCredentials(_ uid: Int) {
        credentials.clear(uid)
    }

    /// 让站点结束 session 这一套网页数据上的登录，没成功只记日志：本机已经不记着这个账号了
    private func endLogin(_ session: WebSession) async {
        do {
            _ = try await site.post(NodeSeek.signOutRequest(), on: session)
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

    /// 要登录的是手机上记着的账号（名字是 username 的，或者要重新登录的 uid）时，把它那套网页数据的设备令牌带到这次登录，站点认得是同一台设备
    private func carryDeviceToken(uid: Int?, username: String, to session: WebSession) {
        let named = sessionStore.accounts.first { $0.user.name?.caseInsensitiveCompare(username) == .orderedSame }?.user.uid
        guard let account = (named ?? uid).flatMap(sessionStore.account), account.webData != session.webData,
              let security = siteTokens.read(account.webData).security else { return }
        var carried = siteTokens.read(session.webData)
        carried.security = security
        siteTokens.write(session.webData, carried)
    }

    /// 换成记着的 uid 这个账号，用它那套网页数据
    private func use(_ uid: Int, _ id: UUID?) {
        let leaving = site.use(site.open(id))
        sessionStore.select(uid)
        sessionStore.loginChanged.send()
        leaving.close()
    }

    /// 登录成功：account 在 session 这套网页数据里登录着，记在本机、换成当前账号，它原来那一套不再用
    private func signedIn(_ account: MyAccount, on session: WebSession) {
        let leaving = site.use(session)
        if let old = sessionStore.signIn(account.user, webData: session.webData) { webData.discard(old) }
        pageInfo.take(account)
        sessionStore.loginChanged.send()
        leaving.close()
    }

    /// 没登录成的一次：关掉这套网页数据上的访问，不再用这套网页数据
    private func discard(_ session: WebSession) {
        session.close()
        if let id = session.webData { webData.discard(id) }
    }
}
