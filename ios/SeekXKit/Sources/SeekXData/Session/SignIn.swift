@_spi(SiteAccess) import SeekXCore
import Foundation

/// 站点接受了的账号密码，和登录成了以后要不要记住它
struct SubmittedForm {
    let credentials: Credentials
    let remember: Bool
}

/// 一次登录，照站点的登录页由 app 直接发请求，都在这次登录的那套网页数据（session）上：账号密码（带验证框的令牌）、两步验证、
/// 邮箱验证码登录、短信动态验证。登录类请求带上设备令牌，回复里给了新令牌就存下（见 `SiteClient.send`）。
/// 登录成了读出是哪个账号交给 finish，账号密码这一路走完的连同站点接受了的账号密码；没登录成就销毁时调 onUnused
public final class SignIn {
    private let site: SiteClient
    private let session: WebSession
    private let tokens: VerificationTokens
    private let knownDevice: (String) -> Void
    private let onUnused: () -> Void
    private let finish: (MyAccount, SubmittedForm?) async -> Void

    /// 站点接受了的账号密码，这次登录顺着它走完（两步验证、站点要求的邮箱验证）时一起交出去
    private var submitted: SubmittedForm?
    private var twoFactor: TwoFactorSession?
    private var emailRequired = false
    private var signedIn = false

    /// 短信动态验证要发的短信，换到短信这一步时用 `newSmsChallenge` 换一条
    public private(set) var smsChallenge = NodeSeek.smsChallenge()

    init(
        site: SiteClient,
        session: WebSession,
        tokens: VerificationTokens,
        knownDevice: @escaping (String) -> Void,
        onUnused: @escaping () -> Void,
        finish: @escaping (MyAccount, SubmittedForm?) async -> Void
    ) {
        self.site = site
        self.session = session
        self.tokens = tokens
        self.knownDevice = knownDevice
        self.onUnused = onUnused
        self.finish = finish
    }

    /// 账号密码登录：先取验证框的令牌（要用户点时由 `HumanVerification` 亮出来），remember 是登录成了以后要不要记住这个账号的密码。
    /// 用户取消验证时抛出 `verificationCancelled`，站点不让登录时抛出带它原话的 SiteRefusal
    public func password(username: String, password: String, remember: Bool) async throws -> SignInReply {
        let captcha = try await tokens.take()
        knownDevice(username)
        let reply = try NodeSeek.parsePasswordSignIn(try await site.post(NodeSeek.passwordSignInRequest(username: username, password: password, captcha: captcha), on: session))
        submitted = SubmittedForm(credentials: Credentials(username: username, password: password), remember: remember)
        return try await reached(reply)
    }

    /// 交两步验证码；没通过时抛出 `OtpRefusal`，这一次登录过期了的要从账号密码重来
    public func otp(_ code: String) async throws -> SignInReply {
        guard let pending = twoFactor else { throw DataError.site("没有等着交两步验证码的登录") }
        let reply: SignInReply
        do {
            reply = try NodeSeek.parseOtpSignIn(try await site.post(NodeSeek.otpSignInRequest(code: code, session: pending), on: session))
        } catch let refusal as OtpRefusal {
            if refusal.expired { twoFactor = nil }
            throw refusal
        }
        return try await reached(reply)
    }

    /// 让站点把登录验证码发到 email，要验证框的令牌。用户取消验证时抛出 `verificationCancelled`，站点没发出去时抛出带它原话的 SiteRefusal
    public func sendEmailCode(_ email: String) async throws {
        let token = try await tokens.take()
        try NodeSeek.checkEmailCodeSent(try await site.post(NodeSeek.emailCodeRequest(email: email, use: .signIn, token: token), on: session))
    }

    /// 用发到 email 的验证码登录；站点拒绝时抛出带它原话的 SiteRefusal
    public func email(_ email: String, code: String) async throws {
        try NodeSeek.checkEmailSignedIn(try await site.post(NodeSeek.emailSignInRequest(email: email, code: code), on: session))
        try await signedIn(emailRequired ? submitted : nil)
    }

    /// 换到短信这一步：换一条要发的短信，这次登录不再顺着账号密码走
    public func newSmsChallenge() -> SmsChallenge {
        submitted = nil
        emailRequired = false
        smsChallenge = NodeSeek.smsChallenge()
        return smsChallenge
    }

    /// 用户发完短信了：每隔 `smsCheckInterval` 问一次站点收到没有，最多问 `smsCheckTimes` 次，收到了就用这个手机号登录。
    /// countryCode 不带加号，两样都只有数字；一直没收到时抛出带网页说法的错误，站点不让登录时抛出带它原话的 SiteRefusal
    public func checkSms(countryCode: String, number: String) async throws {
        let phone = countryCode + number
        let challenge = smsChallenge
        let asking = NodeSeek.smsCheckAddress(phone: phone, challenge: challenge)
        for time in 0..<smsCheckTimes {
            if time > 0 { try await Task.sleep(for: smsCheckInterval) }
            if try await site.read(asking, on: session, parse: NodeSeek.parseSmsReceived) {
                try NodeSeek.checkSmsSignedIn(try await site.post(NodeSeek.smsSignInRequest(phone: phone, challenge: challenge), on: session))
                try await signedIn(nil)
                return
            }
        }
        throw DataError.site(NodeSeek.smsNotReceived)
    }

    /// 不用了：关掉验证框；没登录成时交还这套网页数据
    public func destroy() {
        tokens.close()
        if !signedIn { onUnused() }
    }

    /// 站点让走到 reply 这一步，登录成了就读出是哪个账号
    private func reached(_ reply: SignInReply) async throws -> SignInReply {
        if case .twoFactor(let pending) = reply { twoFactor = pending } else { twoFactor = nil }
        if case .email = reply { emailRequired = true } else { emailRequired = false }
        if reply == .done { try await signedIn(submitted) }
        return reply
    }

    private func signedIn(_ form: SubmittedForm?) async throws {
        let account = try await site.read(NodeSeek.settingPage, on: session) { NodeSeek.parsePageInfo($0)?.account }
        guard let account else { throw UnreadableReply() }
        signedIn = true
        await finish(account, form)
    }
}
