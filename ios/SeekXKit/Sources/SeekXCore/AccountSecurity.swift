import Foundation

/// 发邮箱验证码的用途，和网页一样告诉站点这个码拿去做什么；rawValue 是站点要的 mode
public enum EmailCodeUse: String, Hashable, Sendable {
    /// 改密码：验证码发到账号绑定的邮箱
    case password
    /// 改邮箱：验证码发到新邮箱
    case email
    /// 邮箱动态验证登录：验证码发到要登录的账号绑定的邮箱
    case signIn = "totp"
}

/// 改邮箱前照网页先做的检查没过的地方，message 是网页的原话
public enum EmailProblem: Hashable, Sendable {
    case codeEmpty, passwordEmpty

    public var message: String {
        switch self {
        case .codeEmpty: "请输入验证码"
        case .passwordEmpty: "密码不能为空"
        }
    }
}

/// 改密码前照网页先做的检查没过的地方，message 是网页的原话，新密码不合要求时就是密码要求那一句
public enum PasswordProblem: Hashable, Sendable {
    case oldPasswordEmpty, codeEmpty, ruleBroken, mismatch

    public var message: String {
        switch self {
        case .oldPasswordEmpty: "原密码不能为空"
        case .codeEmpty: "请输入验证码"
        case .ruleBroken: AccountSecurity.passwordHint
        case .mismatch: "密码不匹配"
        }
    }
}

/// 网页设置页"联系方式"一栏的：绑定的邮箱（没绑时为 nil），绑没绑 Telegram
public struct SettingContact: Hashable, Sendable {
    public let email: String?
    public let telegramBound: Bool
}

/// 一次登录：从哪个 IP、什么时候，时间认不出时为 nil
public struct SignInRecord: Hashable, Sendable {
    public let ip: String
    public let time: Date?
}

/// 两步验证刚启用时站点给的：密钥，和放进验证器的 otpauth 链接，二维码里也是这个链接
public struct OtpSecret: Hashable, Sendable {
    public let secret: String
    public let uri: String
}

/// 网页设置页的"安全""联系方式""双因素验证"三栏：最近登录的地址、改密码、改邮箱、两步验证，规则和检查和网页一致
enum AccountSecurity {
    private static let passwordPath = "/api/account/changePassword"
    private static let passwordByEmailPath = "/api/account/changePasswordByEmail"
    private static let emailCodePath = "/api/email"
    private static let emailPath = "/api/account/changeEmail"

    /// 网页对新密码的要求，规则和提示都是网页的
    private static let passwordRule = UTF16Regex("^[0-9a-zA-Z.\\-_]{6,18}$")
    static let passwordHint = "密码长度范围在6-18个字符内，且仅允许 a-z A-Z 0-9 和 \"-_.\" 等字符."
    static let passwordChanged = "密码修改成功"
    private static let passwordFailed = "密码修改失败"

    static let emailChanged = "邮箱修改成功"
    private static let emailInvalid = "邮箱不正确"

    /// 网页发验证码前检查邮箱用的规则，先转成小写再比；网页正则里的 \s 只认 ASCII 空白
    private static let emailRule = UTF16Regex(
        #"^(([^<>()\[\]\\.,;:[ \t\n\x0B\f\r]@"]+(\.[^<>()\[\]\\.,;:[ \t\n\x0B\f\r]@"]+)*)|(".+"))@((\[[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}])|(([a-zA-Z\-0-9]+\.)+[a-zA-Z]{2,}))$"#
    )

    /// 验证码发出去之后网页的提示，和网页一样过 60 秒才能再发
    static let emailCodeSent = "验证码已经发送，如未收到请检查垃圾邮件"
    private static let emailCodeFailed = "操作失败"
    static let emailCodeIntervalSeconds = 60

    private static let otpPath = "/api/account/otp"
    static let otpStatusUrl = siteApi("/api/account/otp-status")
    private static let otpStatusFailed = "获取otp状态失败"
    private static let otpCreateFailed = "创建otp失败"
    private static let otpRemoveFailed = "关闭otp失败"
    private static let otpPasswordEmpty = "请输入账户密码"

    static let signInHistoryUrl = siteApi("/api/account/signIn-history")
    private static let signInHistoryFailed = "获取登录历史失败"

    /// Cloudflare 人机验证给的令牌，网页发验证码时说明它来自 Turnstile 第 3 版
    private static let captchaSource = "turnstile"
    private static let captchaVersion = "v3"

    /// 设置页内嵌的登录信息里的联系方式
    static func contact(_ config: JSONObject) -> SettingContact {
        SettingContact(email: config.object("user")?.string("email").flatMap { $0.isBlank ? nil : $0 }, telegramBound: TelegramLink.isBound(config))
    }

    /// 用原密码改之前照网页检查，没问题时为 nil
    static func passwordProblem(oldPassword: String, password: String, again: String) -> PasswordProblem? {
        oldPassword.isBlank ? .oldPasswordEmpty : newPasswordProblem(password, again)
    }

    /// 用邮箱验证码改之前照网页检查，没问题时为 nil
    static func passwordByEmailProblem(code: String, password: String, again: String) -> PasswordProblem? {
        code.isEmpty ? .codeEmpty : newPasswordProblem(password, again)
    }

    static func passwordRequest(oldPassword: String, password: String) -> SiteRequest {
        SiteRequest(path: passwordPath, body: Requests.json(["oldPassword": oldPassword, "password": password]), tokens: .renew)
    }

    static func passwordByEmailRequest(code: String, password: String) -> SiteRequest {
        SiteRequest(path: passwordByEmailPath, body: Requests.json(["password": password, "captcha": code]), tokens: .renew)
    }

    static func checkPasswordChanged(_ text: String) throws {
        try Responses.accepted(text, refused: passwordFailed)
    }

    /// 让站点把验证码发到 email。token 是这一次 Cloudflare 人机验证给的，用一次就作废
    static func emailCodeRequest(email: String, use: EmailCodeUse, token: String) -> SiteRequest {
        SiteRequest(
            path: emailCodePath,
            body: Requests.json(["email": email, "mode": use.rawValue, "token": token, "source": captchaSource, "version": captchaVersion])
        )
    }

    static func checkEmailCodeSent(_ text: String) throws {
        try Responses.accepted(text, refused: emailCodeFailed)
    }

    /// 发验证码到 email 之前照网页检查它像不像邮箱，没问题时为 nil
    static func emailAddressProblem(_ email: String) -> String? { emailRule.wholeMatch(in: email.lowercased()) == nil ? emailInvalid : nil }

    /// 改邮箱之前照网页检查，先看验证码再看密码，没问题时为 nil
    static func emailProblem(code: String, password: String) -> EmailProblem? {
        if code.isEmpty { return .codeEmpty }
        return password.isBlank ? .passwordEmpty : nil
    }

    /// 把绑定的邮箱换成 email：code 是发到 email 的验证码，password 是账户密码
    static func emailRequest(email: String, code: String, password: String) -> SiteRequest {
        SiteRequest(path: emailPath, body: Requests.json(["email": email, "password": password, "captcha": code]))
    }

    static func checkEmailChanged(_ text: String) throws {
        try Responses.accepted(text)
    }

    /// 最近登录的地址和时间，照站点给的先后
    static func signInHistory(_ text: String) throws -> [SignInRecord] {
        let json = try Responses.accepted(text, refused: signInHistoryFailed)
        guard json.array("historyIp") != nil else { throw UnreadableReply() }
        return json.objects("historyIp").compactMap { item in item.string("ip").map { SignInRecord(ip: $0, time: item.date("time")) } }
    }

    /// 两步验证开没开
    static func otpEnabled(_ text: String) throws -> Bool { try Responses.accepted(text, refused: otpStatusFailed).bool("enabled") == true }

    /// 启用、关闭两步验证之前照网页检查账户密码，没问题时为 nil
    static func otpPasswordProblem(_ password: String) -> String? { password.isEmpty ? otpPasswordEmpty : nil }

    /// 启用两步验证（enable 为 true）或关闭，都要账户密码
    static func otpRequest(enable: Bool, password: String) -> SiteRequest {
        SiteRequest(path: otpPath, body: Requests.json(["action": enable ? "create" : "remove", "password": password]))
    }

    static func otpCreated(_ text: String) throws -> OtpSecret {
        let json = try Responses.accepted(text, refused: otpCreateFailed)
        guard let secret = json.string("secret"), let uri = json.string("uri") else { throw UnreadableReply() }
        return OtpSecret(secret: secret, uri: uri)
    }

    static func checkOtpRemoved(_ text: String) throws {
        try Responses.accepted(text, refused: otpRemoveFailed)
    }

    private static func newPasswordProblem(_ password: String, _ again: String) -> PasswordProblem? {
        if passwordRule.wholeMatch(in: password) == nil { return .ruleBroken }
        return password != again ? .mismatch : nil
    }
}
