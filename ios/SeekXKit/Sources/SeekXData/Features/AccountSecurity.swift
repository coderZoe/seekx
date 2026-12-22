@_spi(SiteAccess) import SeekXCore
import Combine
import WebKit

private let loginMessage = "登录后才能管理账号与安全"

/// 两步验证开没开
public enum TwoFactor: Equatable, Sendable {
    /// 还不知道：还没取过，或者正在取
    case unknown
    /// 没取到，原因是给用户看的话
    case failed(String)
    case on
    case off
}

/// 绑定的邮箱知道没有
public enum BoundEmail: Equatable, Sendable {
    /// 还不知道：还没读过，或者正在读
    case unknown
    /// 没读到，原因是给用户看的话
    case failed(String)
    /// 知道了，没绑定时为 nil
    case known(String?)
}

/// 绑没绑 Telegram 知道没有
public enum BoundTelegram: Equatable, Sendable {
    /// 还不知道：还没读过，或者正在读
    case unknown
    /// 没读到，原因是给用户看的话
    case failed(String)
    case unbound
    /// 绑了，后面是绑定的 Telegram 账号的名字，还没取到或者没取到时为 nil
    case bound(String?)
}

/// 账号与安全，照网页设置页的"安全""联系方式""双因素验证"三栏：最近登录的地址，改密码，绑定的邮箱和改邮箱，
/// Telegram 提醒的绑定和解绑，两步验证开没开和开关。开没开、绑了什么属于登录的账号，只放在内存里，换了账号或退出时回到还不知道
public final class AccountSecurity: ObservableObject {
    /// 两步验证开没开
    @Published public private(set) var twoFactor: TwoFactor = .unknown

    /// 刚启用两步验证时站点给的密钥，站点只给这一次：留到用户说加进验证器了（`otpSaved`），中途离开页面再回来还在
    @Published public private(set) var newOtp: OtpSecret?

    /// 绑定的邮箱
    @Published public private(set) var email: BoundEmail = .unknown

    /// 绑没绑 Telegram 和绑定的账号
    @Published public private(set) var telegram: BoundTelegram = .unknown

    /// 绑定 Telegram 时要给用户看的 Telegram 授权页，没在绑定时为 nil
    @Published public private(set) var telegramAuthPage: WKWebView?

    private let site: SiteClient
    private let sessionStore: SessionStore
    private let webViews: WebViews
    private let pacer: RequestPacer
    /// 正在取的那一次 Telegram 授权
    private var telegramAuth: TelegramAuthorization?
    private let credentials = CredentialStore()
    private let twoFactorLoading = AsyncLock()
    private let contactLoading = AsyncLock()

    init(site: SiteClient, sessionStore: SessionStore, webViews: WebViews, pacer: RequestPacer) {
        self.site = site
        self.sessionStore = sessionStore
        self.webViews = webViews
        self.pacer = pacer
        sessionStore.followIdentity { [weak self] _ in
            self?.twoFactor = .unknown
            self?.newOtp = nil
            self?.email = .unknown
            self?.telegram = .unknown
        }
    }

    /// 重新取两步验证开没开，进账号与安全页时调用；取的时候照常用已知的
    public func refreshTwoFactor() async {
        await loadTwoFactor(always: true)
    }

    /// 还不知道或者上次没取到时取一次，进两步验证页时调用
    public func ensureTwoFactor() async {
        await loadTwoFactor(always: false)
    }

    /// 重新读绑定的邮箱和 Telegram，进账号与安全页时调用；读的时候照常用已知的
    public func refreshContact() async {
        await loadContact(always: true) { false }
    }

    /// 邮箱还不知道或者上次没读到时读一次，进邮箱页、改密码页时调用
    public func ensureEmail() async {
        await loadContact(always: false) { [weak self] in
            if case .known = self?.email { true } else { false }
        }
    }

    /// Telegram 还不知道或者上次没读到时读一次，进 Telegram 页时调用
    public func ensureTelegram() async {
        await loadContact(always: false) { [weak self] in
            switch self?.telegram {
            case .unbound: true
            case .bound(let name): name != nil
            default: false
            }
        }
    }

    /// 照网页绑定 Telegram：取机器人编号，在隐藏网页里弹出 Telegram 的授权页（`telegramAuthPage`），
    /// 用户同意后把授权数据交给站点；绑上了返回 true，用户关掉授权页返回 false
    public func bindTelegram() async throws -> Bool {
        _ = try sessionStore.requireUser(loginMessage)
        let owner = sessionStore.identity
        let session = site.session
        let auth = TelegramAuthorization(webViews: webViews, pacer: pacer)
        auth.onPage = { [weak self, weak auth] page in
            if let self, telegramAuth === auth { telegramAuthPage = page }
        }
        closeTelegramAuth()
        telegramAuth = auth
        defer { if telegramAuth === auth { telegramAuth = nil } }
        let botId = try await site.read(NodeSeek.telegramBotUrl, on: session) { try NodeSeek.parseTelegramBot($0) }
        guard case .granted(let data) = try await auth.run(botId, as: session.cookies) else { return false }
        try NodeSeek.checkTelegramBound(try await site.post(NodeSeek.telegramBindRequest(data), on: session))
        guard owner == sessionStore.identity else { return true }
        telegram = .bound(nil)
        await loadTelegramName(owner)
        return true
    }

    /// 不绑了：用户关掉了 Telegram 的授权页，或者离开了绑定的页面。已经同意授权、正在交给站点的照样做完
    public func closeTelegramAuth() {
        telegramAuth?.close()
        telegramAuthPage = nil
    }

    /// 解除绑定的 Telegram
    public func unbindTelegram() async throws {
        _ = try sessionStore.requireUser(loginMessage)
        let owner = sessionStore.identity
        try NodeSeek.checkTelegramUnbound(try await site.post(NodeSeek.telegramUnbindRequest()))
        if owner == sessionStore.identity { telegram = .unbound }
    }

    /// 用账户密码启用两步验证，站点给的密钥放进 `newOtp`
    public func enableOtp(password: String) async throws {
        _ = try sessionStore.requireUser(loginMessage)
        let owner = sessionStore.identity
        if let problem = NodeSeek.otpPasswordProblem(password) { throw DataError.checkFailed(problem) }
        let secret = try NodeSeek.parseOtpCreated(try await site.post(NodeSeek.otpRequest(enable: true, password: password)))
        guard owner == sessionStore.identity else { return }
        newOtp = secret
        twoFactor = .on
    }

    /// 用户把 `newOtp` 加进验证器了，不再留着
    public func otpSaved() {
        newOtp = nil
    }

    /// 用账户密码关闭两步验证
    public func disableOtp(password: String) async throws {
        _ = try sessionStore.requireUser(loginMessage)
        let owner = sessionStore.identity
        if let problem = NodeSeek.otpPasswordProblem(password) { throw DataError.checkFailed(problem) }
        try NodeSeek.checkOtpRemoved(try await site.post(NodeSeek.otpRequest(enable: false, password: password)))
        guard owner == sessionStore.identity else { return }
        newOtp = nil
        twoFactor = .off
    }

    /// 最近登录的地址和时间，每次看都从站点取
    public func signInHistory() async throws -> [SignInRecord] {
        _ = try sessionStore.requireUser(loginMessage)
        return try await site.read(NodeSeek.signInHistoryUrl) { try NodeSeek.parseSignInHistory($0) }
    }

    /// 把绑定的邮箱换成 address：code 是发到它的验证码，password 是账户密码，交之前由页面照网页检查（`NodeSeek.emailProblem`）
    public func changeEmail(_ address: String, code: String, password: String) async throws {
        _ = try sessionStore.requireUser(loginMessage)
        let owner = sessionStore.identity
        try NodeSeek.checkEmailChanged(try await site.post(NodeSeek.emailRequest(email: address, code: code, password: password)))
        if owner == sessionStore.identity { email = .known(address) }
    }

    /// 让站点把验证码发到 address，先从 tokens 取一个人机验证令牌，令牌用过就作废
    public func sendEmailCode(_ tokens: VerificationTokens, to address: String, use: EmailCodeUse) async throws {
        _ = try sessionStore.requireUser(loginMessage)
        let token = try await tokens.take()
        try NodeSeek.checkEmailCodeSent(try await site.post(NodeSeek.emailCodeRequest(email: address, use: use, token: token)))
    }

    /// 用原密码验证身份改密码，交之前由页面照网页检查（`NodeSeek.passwordProblem`）；改成了时，记住的密码换成新的
    public func changePassword(old: String, new password: String) async throws {
        let uid = try sessionStore.requireUser(loginMessage).uid
        try NodeSeek.checkPasswordChanged(try await site.post(NodeSeek.passwordRequest(oldPassword: old, password: password)))
        credentials.passwordChanged(uid, to: password)
    }

    /// 用发到绑定邮箱的验证码 code 验证身份改密码，交之前由页面照网页检查（`NodeSeek.passwordByEmailProblem`）；改成了时，记住的密码换成新的
    public func changePasswordByEmail(code: String, new password: String) async throws {
        let uid = try sessionStore.requireUser(loginMessage).uid
        try NodeSeek.checkPasswordChanged(try await site.post(NodeSeek.passwordByEmailRequest(code: code, password: password)))
        credentials.passwordChanged(uid, to: password)
    }

    /// 从网页设置页一次读出绑定的邮箱和绑没绑 Telegram，绑了再取绑定的账号；always 为 false 且 known 时不读；读不到时已知的照旧，还不知道的记成没读到
    private func loadContact(always: Bool, known: () -> Bool) async {
        await contactLoading.lock()
        defer { contactLoading.unlock() }
        if !always, known() { return }
        let owner = sessionStore.identity
        if case .failed = email { email = .unknown }
        if case .failed = telegram { telegram = .unknown }
        let contact: SettingContact
        do {
            _ = try sessionStore.requireUser(loginMessage)
            contact = try await site.read(NodeSeek.settingPage) { try NodeSeek.parseContact($0) }
        } catch is CancellationError {
            return
        } catch {
            guard owner == sessionStore.identity else { return }
            Diagnostics.failed("读绑定的邮箱和 Telegram", error)
            if email == .unknown { email = .failed(error.userMessage) }
            if telegram == .unknown { telegram = .failed(error.userMessage) }
            return
        }
        guard owner == sessionStore.identity else { return }
        email = .known(contact.email)
        guard contact.telegramBound else {
            telegram = .unbound
            return
        }
        if case .bound = telegram {} else { telegram = .bound(nil) }
        await loadTelegramName(owner)
    }

    /// 取绑定的 Telegram 账号的名字；没取到时照旧是"绑了"，名字留空
    private func loadTelegramName(_ owner: Identity) async {
        let name: String
        do {
            name = try await site.read(NodeSeek.telegramAccountUrl) { try NodeSeek.parseTelegramName($0) }
        } catch {
            if !(error is CancellationError) { Diagnostics.failed("取绑定的 Telegram 账号", error) }
            return
        }
        guard owner == sessionStore.identity, case .bound = telegram else { return }
        telegram = .bound(name)
    }

    /// always 为 false 时已经知道开没开就不取；取不到时已知的照旧，还不知道时记成 `.failed`
    private func loadTwoFactor(always: Bool) async {
        await twoFactorLoading.lock()
        defer { twoFactorLoading.unlock() }
        if !always, twoFactor == .on || twoFactor == .off { return }
        let owner = sessionStore.identity
        if case .failed = twoFactor { twoFactor = .unknown }
        do {
            _ = try sessionStore.requireUser(loginMessage)
            let on = try await site.read(NodeSeek.otpStatusUrl) { try NodeSeek.parseOtpEnabled($0) }
            if owner == sessionStore.identity { twoFactor = on ? .on : .off }
        } catch is CancellationError {
            return
        } catch {
            Diagnostics.failed("取两步验证开没开", error)
            if owner == sessionStore.identity, twoFactor == .unknown { twoFactor = .failed(error.userMessage) }
        }
    }
}
