import Combine
import Foundation
import SeekXCore
import SeekXData
import SeekXUI

/// 登录页露出来的是哪一步
enum LoginStep: Equatable {
    /// 账号密码
    case password
    /// 账号开了两步验证，填验证器里的 6 位数字
    case twoFactor
    /// 填邮箱验证码登录：fixedEmail 是站点带过来的邮箱，自己选邮箱动态验证时为 nil、邮箱由用户填；required 为 true 是站点要求这次登录验证邮箱，false 是用户自己改用邮箱
    case email(fixedEmail: String?, required: Bool)
    /// 短信动态验证：用要登录的手机号把 challenge 发出去
    case sms(SmsChallenge)
}

/// 两步验证码几位
let otpLength = 6

/// 短信动态验证默认的国家码
private let defaultCountryCode = "86"

/// 登录页的状态，随页面关闭一起结束：一次登录（`SignIn`），按站点的回复在账号密码、两步验证、邮箱验证码、短信动态验证之间换，
/// 人机验证由 app 统一的验证卡片露出来。账号密码只放在内存里，登录成功且勾选记住时才加密保存；uid 是要重新登录的账号，填好它记住的账号密码。
/// 登录由页面出现时的 `open` 开始，不在建它时开始：开登录会改正在跑的验证页，界面还在画的时候不能改
final class LoginModel: ObservableObject {
    @Published var username = ""
    @Published var password = ""
    @Published var otp = ""
    @Published var email = ""
    @Published var countryCode = defaultCountryCode
    @Published var phone = ""
    @Published var rememberPassword = true
    let toasts = ToastState()

    @Published private(set) var hasSaved = false
    @Published private(set) var step = LoginStep.password

    /// 交给站点了、在等它回话
    @Published private(set) var busy = false
    @Published private(set) var error: String?

    /// 两步验证码没通过时站点给的改用邮箱登录的入口，没给时为 nil
    @Published private(set) var emailFallback: EmailSignIn?

    /// 登录成了，页面该关了
    @Published private(set) var finished = false

    /// 邮箱登录的验证码：发到邮箱，过 60 秒才能再发，结果写在验证码框下面
    private(set) lazy var emailCode = EmailCode { [weak self] address in
        guard let signIn = self?.signIn else { throw CancellationError() }
        try await signIn.sendEmailCode(address)
    }

    private let forum: Forum
    let uid: Int?
    /// 这次登录，页面出现以前为 nil
    private var signIn: SignIn?

    /// 交给站点、还在等它回话的那一步
    private var talking: Task<Void, Never>?

    init(forum: Forum, uid: Int?) {
        self.forum = forum
        self.uid = uid
    }

    isolated deinit {
        talking?.cancel()
        signIn?.destroy()
    }

    /// 页面出现时开始这次登录：开一次登录（这次登录自己的访问、提前在后台跑的人机验证），填好要重新登录的账号记住的账号密码；
    /// 页面再出现（从后面的页面回来）时已经开过，不再开
    func open() {
        guard signIn == nil else { return }
        signIn = forum.login.openSignIn(uid: uid) { [weak self] in self?.finished = true }
        if let uid, let saved = forum.login.savedCredentials(uid) {
            username = saved.username
            password = saved.password
            hasSaved = true
        }
    }

    func submitPassword() {
        guard !busy else { return }
        error = NodeSeek.credentialsProblem(username: username, password: password)
        guard error == nil else { return }
        guard let signIn else { return }
        let (name, secret, remember) = (username, password, rememberPassword)
        talk { [weak self] in
            let reply = try await signIn.password(username: name, password: secret, remember: remember)
            self?.reach(reply)
        }
    }

    /// 交两步验证码；站点说这次登录过期了时回到账号密码，给了改用邮箱的入口时记下
    func submitOtp() {
        guard !busy, otp.count == otpLength, let signIn else { return }
        let code = otp
        talk { [weak self] in
            do {
                let reply = try await signIn.otp(code)
                self?.reach(reply)
            } catch let refusal as OtpRefusal {
                if !Task.isCancelled { self?.refused(refusal) }
                throw refusal
            }
        }
    }

    /// 两步验证码没通过：给了改用邮箱的入口时记下，说这次登录过期了时回到账号密码
    private func refused(_ refusal: OtpRefusal) {
        if let fallback = refusal.emailFallback { emailFallback = fallback }
        if refusal.expired {
            step = .password
            otp = ""
        }
    }

    /// 两步验证填不出来，照站点给的入口改用邮箱登录
    func useEmailInstead() {
        guard let fallback = emailFallback else { return }
        turn(.email(fixedEmail: fallback.email, required: false))
    }

    func openEmail() {
        turn(.email(fixedEmail: nil, required: false))
    }

    /// 换到短信动态验证：换一条要发的短信
    func openSms() {
        guard let signIn else { return }
        turn(.sms(signIn.newSmsChallenge()))
    }

    /// 从别的步骤回到账号密码；已经在账号密码时返回 false，由页面自己关掉
    func back() -> Bool {
        guard step != .password else { return false }
        turn(.password)
        otp = ""
        return true
    }

    func sendEmailCode() {
        error = nil
        emailCode.send(emailAddress)
    }

    func submitEmailCode() {
        guard !busy, let signIn else { return }
        let (address, code) = (emailAddress, emailCode.code.trimmingCharacters(in: .whitespaces))
        talk { try await signIn.email(address, code: code) }
    }

    /// 用户发完短信了，问站点收到没有
    func checkSms() {
        guard !busy, let signIn else { return }
        let code = countryCode.filter(\.isNumber)
        let number = phone.filter(\.isNumber)
        error = NodeSeek.smsPhoneProblem(countryCode: code, number: number)
        guard error == nil else { return }
        talk { try await signIn.checkSms(countryCode: code, number: number) }
    }

    func forgetSaved() {
        guard let uid else { return }
        forum.login.forgetCredentials(uid)
        username = ""
        password = ""
        hasSaved = false
    }

    /// 邮箱登录用的邮箱：站点带过来的，或者用户填的
    private var emailAddress: String {
        if case .email(let fixed?, _) = step { return fixed }
        return email.trimmingCharacters(in: .whitespaces)
    }

    /// 站点让走到的下一步；登录成了时页面随即关掉
    private func reach(_ reply: SignInReply) {
        guard !Task.isCancelled else { return }
        switch reply {
        case .done: break
        case .twoFactor:
            emailFallback = nil
            arrive(.twoFactor)
        case .email(let sign): arrive(.email(fixedEmail: sign.email, required: true))
        }
    }

    /// 用户自己换到 next 这一步：还在等站点回话的那一步不要了，前面填的验证码也清掉
    private func turn(_ next: LoginStep) {
        talking?.cancel()
        signIn?.startOver()
        emailCode.clear()
        arrive(next)
    }

    private func arrive(_ next: LoginStep) {
        step = next
        error = nil
        busy = false
    }

    /// 把这一步交给站点，等它回话，出错时显示原因；用户自己换到别的步骤后（`turn`）它的回话和错误都不算数。
    /// 等的时候不抓着这份状态（action 里也不抓），页面关掉时它随即释放，没做完的这一步跟着停下
    private func talk(_ action: @escaping () async throws -> Void) {
        error = nil
        busy = true
        talking = Task { [weak self] in
            do {
                try await action()
            } catch {
                guard !Task.isCancelled else { return }
                self?.busy = false
                self?.error = error.userMessage
            }
        }
    }
}
