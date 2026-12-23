import Foundation

/// 短信动态验证要发的短信：用要登录的手机号把 `content` 发到 `receiver`
public struct SmsChallenge: Hashable, Sendable {
    let code: String

    public var content: String { SignIn.smsPrefix + code }

    /// 收短信的号码的国家码，不带加号
    public var receiverCountryCode: String { SignIn.smsReceiverCountryCode }

    public var receiverNumber: String { SignIn.smsReceiverNumber }

    /// 照网页写成"+1 6027538623"
    public var receiver: String { "+\(receiverCountryCode) \(receiverNumber)" }
}

/// 账号密码或两步验证之后站点让走的下一步
public enum SignInReply: Hashable, Sendable {
    /// 登录成了
    case done
    /// 账号开了两步验证，带着这一次的 session 交验证器里的数字
    case twoFactor(TwoFactorSession)
    /// 站点要求这次登录验证邮箱
    case email(EmailSignIn)
}

/// 站点让改用邮箱验证码登录：email 是站点带过来的邮箱，没带时为 nil
public struct EmailSignIn: Hashable, Sendable {
    public let email: String?
}

/// 两步验证这一次登录的 session，只给交验证码时用
public struct TwoFactorSession: Hashable, Sendable {
    let session: String
}

/// 两步验证码没通过，message 是站点的原话：expired 为 true 是这次登录过期了，要从账号密码重来；emailFallback 是站点给的改用邮箱登录的入口，没给时为 nil
public final class OtpRefusal: SiteRefusal, @unchecked Sendable {
    public let expired: Bool
    public let emailFallback: EmailSignIn?

    init(_ message: String, expired: Bool, emailFallback: EmailSignIn?) {
        self.expired = expired
        self.emailFallback = emailFallback
        super.init(message)
    }
}

/// 登录：站点的登录页和注册页、读登录信息的页面脚本、账号密码和两步验证、邮箱验证码登录、短信动态验证、退出登录
enum SignIn {
    static let loginUrl = NodeSeek.baseUrl + "/signIn.html"
    static let registerUrl = NodeSeek.baseUrl + "/register.html"
    static let accountScript = "window.__config__ ? window.__config__.user : null"

    private static let signInPath = "/api/account/signIn"
    private static let emailSignInPath = "/api/account/emailSignIn"

    /// 站点要求验证邮箱时让跳去的邮箱登录页，email 带着邮箱
    private static let emailSignInPage = "/emailSignIn.html"
    private static let emailParam = "email="

    /// 账号密码登录带的验证框令牌，和说是哪家的验证框
    private static let captchaTokenHeader = "x-captcha-token"
    private static let captchaSourceHeader = "x-captcha-source"
    private static let captchaSource = "turnstile"

    /// 两步验证这一次登录过期了
    private static let otpExpired = "OTP_EXPIRED_OR_NOT_EXIST"
    private static let failed = "操作失败"

    /// 短信动态验证，照网页的短信登录页：随机生成 4 位数字，让用户用要登录的手机号把"nodeseek"加这 4 位发到站点的美国号码
    private static let smsCodeDigits = 4
    static let smsPrefix = "nodeseek"
    static let smsReceiverCountryCode = "1"
    static let smsReceiverNumber = "6027538623"
    private static let smsCheckPath = "/api/sms-challenge/phone/"
    private static let smsSignInPath = "/api/account/smsSignIn"

    /// 站点一直没收到这条短信时网页的说法
    static let smsNotReceived = "验证失败"

    static func signOutRequest() -> SiteRequest {
        SiteRequest(path: "/api/account/signOut", body: nil, headers: [Requests.challengeHeader: Requests.challengeToken])
    }

    /// 账号密码登录，captcha 是验证框给的令牌
    static func passwordRequest(username: String, password: String, captcha: String) -> SiteRequest {
        SiteRequest(
            path: signInPath,
            body: Requests.json(["username": username, "password": password]),
            headers: [captchaTokenHeader: captcha, captchaSourceHeader: captchaSource],
            tokens: .signIn
        )
    }

    /// 交两步验证码
    static func otpRequest(code: String, session: TwoFactorSession) -> SiteRequest {
        SiteRequest(path: signInPath, body: Requests.json(["otp_code": code, "otp_session": session.session]), tokens: .signIn)
    }

    /// 用发到邮箱的验证码登录
    static func emailRequest(email: String, code: String) -> SiteRequest {
        SiteRequest(path: emailSignInPath, body: Requests.json(["email": email, "code": code]), tokens: .signIn)
    }

    /// 账号密码登录的回复：要两步验证、要验证邮箱，或者登录成了；没登录成时抛出带站点原话的 `SiteRefusal`
    static func passwordReply(_ text: String) throws -> SignInReply {
        let json = try Responses.accepted(text)
        if json.bool("need2FA") == true {
            guard let session = json.string("otpSession") else { throw UnreadableReply() }
            return .twoFactor(TwoFactorSession(session: session))
        }
        return redirected(json.string("redirect"))
    }

    /// 两步验证的回复：要验证邮箱，或者登录成了；没通过时抛出 `OtpRefusal`
    static func otpReply(_ text: String) throws -> SignInReply {
        guard let json = JSONObject(text: text) else { throw UnreadableReply() }
        if json.bool("success") == true { return redirected(json.string("redirect")) }
        throw OtpRefusal(
            json.string("message") ?? failed,
            expired: json.string("error") == otpExpired,
            emailFallback: json.string("redirectEmail").flatMap(emailPage)
        )
    }

    static func checkEmailSignedIn(_ text: String) throws {
        try Responses.accepted(text)
    }

    /// 登录请求成了以后站点让跳去的地方：跳去邮箱登录页是要验证邮箱，别的都是登录成了
    private static func redirected(_ redirect: String?) -> SignInReply {
        redirect.flatMap(emailPage).map(SignInReply.email) ?? .done
    }

    /// url 是站点的邮箱登录页时读出带着的邮箱，不是邮箱登录页时为 nil
    private static func emailPage(_ url: String) -> EmailSignIn? {
        guard let resolved = URL(string: url, relativeTo: URL(string: NodeSeek.baseUrl + "/")),
              let components = URLComponents(url: resolved, resolvingAgainstBaseURL: true),
              components.host == NodeSeek.host, components.path == emailSignInPage else { return nil }
        let email = components.percentEncodedQuery?.split(separator: "&").first { $0.hasPrefix(emailParam) }
            .map { String($0.dropFirst(emailParam.count)) }
        return EmailSignIn(email: email.flatMap(\.formURLDecoded)?.nonEmpty)
    }

    static func smsChallenge() -> SmsChallenge {
        SmsChallenge(code: (0..<smsCodeDigits).map { _ in String(Int.random(in: 0...9)) }.joined())
    }

    /// 交给站点前检查用户名和密码填没填，提示照网页；没问题时为 nil
    static func credentialsProblem(username: String, password: String) -> String? {
        username.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty ? "用户名及密码不能为空" : nil
    }

    /// 核对前检查手机号，网页只查号码有没有填，国家码是 app 另外查的；没问题时为 nil
    static func smsPhoneProblem(countryCode: String, number: String) -> String? {
        if number.isEmpty { return "请输入手机号" }
        return countryCode.isEmpty ? "请输入国家码" : nil
    }

    /// 问站点有没有收到 phone 发来的这条短信，phone 照网页是国家码直接接着号码
    static func smsCheckAddress(phone: String, challenge: SmsChallenge) -> SiteAddress {
        siteApi("\(smsCheckPath)\(phone)?code=\(challenge.code)")
    }

    /// 站点收到了这条短信
    static func smsReceived(_ text: String) throws -> Bool {
        guard let json = JSONObject(text: text) else { throw UnreadableReply() }
        return json.bool("success") == true
    }

    /// 站点收到短信以后用这个手机号登录
    static func smsSignInRequest(phone: String, challenge: SmsChallenge) -> SiteRequest {
        SiteRequest(path: smsSignInPath, body: Requests.json(["phone": phone, "code": challenge.code]))
    }

    static func checkSmsSignedIn(_ text: String) throws {
        try Responses.accepted(text)
    }
}
