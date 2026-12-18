import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 登录页内容最宽多少，平板和横屏时居中
let contentMaxWidth: CGFloat = 420
private let sidePadding: CGFloat = 24
private let logoWidth: CGFloat = 118
private let logoHeight: CGFloat = 139
private let fieldGap: CGFloat = 12
private let codeBoxWidth: CGFloat = 44
private let codeBoxHeight: CGFloat = 54
private let codeBoxRadius: CGFloat = 12
private let smsCardRadius: CGFloat = 16
private let countryCodeWidth: CGFloat = 96
private let spinnerSize: CGFloat = 18
private let copyIcon: CGFloat = 20

/// 入场：内容一块块往上淡入，每块 0.55 秒，相隔 0.07 秒，往上滑 14
private let entranceItem = 0.55
private let entranceStagger = 0.07
private let entranceRise: CGFloat = 14
private let stepFade = Animation.easeInOut(duration: 0.22)

/// 提示跟在这一步内容的下面：胶囊自己上下留 12，再加 4，离最后一块内容 16
private let toastGap: CGFloat = 4

/// 没装短信 app 时的提示
private let noSmsApp = "没有找到能发短信的 app"

/// 登录页：首页是会动的标志、账号密码和登录，下面换邮箱、短信动态验证，最底下注册和在网页中登录；
/// 两步验证、验证邮箱、邮箱和短信登录是同一页里换着露出来的几步，左上角返回先回到账号密码；提示跟在这一步内容的下面，不放在空着的屏幕底部。
/// uid 是要重新登录的账号，填好它记住的账号密码，添加账号时为 nil；note 是为什么来登录页，红字写在名字下面
public struct LoginScreen: View {
    private let forum: Forum
    private let note: String?
    private let onClose: () -> Void
    @StateObject private var model: LoginModel
    @State private var appeared = false
    @State private var web: WebSignIn?

    public init(forum: Forum, uid: Int?, note: String?, onClose: @escaping () -> Void) {
        self.forum = forum
        self.note = note
        self.onClose = onClose
        _model = StateObject(wrappedValue: LoginModel(forum: forum, uid: uid))
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                BackButton { if !model.back() { onClose() } }
                Spacer()
                if model.hasSaved, model.step == .password {
                    PlainIconButton("清除记住的账号", action: model.forgetSaved) { Image(icon: .close) }
                }
            }
            .padding(.horizontal, 4)
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        VStack(spacing: 0) {
                            step
                            ToastHost(model.toasts).frame(height: 70).padding(.top, toastGap)
                        }
                        if model.step == .password {
                            Spacer(minLength: 18)
                            LoginFooter { web = $0 }.entrance(7, appeared)
                        }
                    }
                    .frame(maxWidth: contentMaxWidth)
                    .frame(minHeight: proxy.size.height, alignment: .top)
                    .padding(.horizontal, sidePadding)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .id(stepKey)
            .transition(.opacity)
            .animation(stepFade, value: stepKey)
        }
        .background(Theme.surface)
        .onAppear {
            model.open()
            appeared = true
        }
        .onChange(of: model.finished) { done in if done { onClose() } }
        .modal(item: $web) { way in
            LoginWebPage(forum: forum, way: way, uid: model.uid) { onClose() }
        }
    }

    private var stepKey: String {
        switch model.step {
        case .password: "password"
        case .twoFactor: "twoFactor"
        case .email: "email"
        case .sms: "sms"
        }
    }

    @ViewBuilder
    private var step: some View {
        switch model.step {
        case .password: PasswordStep(model: model, note: note, appeared: appeared)
        case .twoFactor: TwoFactorStep(model: model)
        case .email(let fixed, let required): EmailStep(model: model, code: model.emailCode, fixedEmail: fixed, required: required)
        case .sms(let challenge): SmsStep(model: model, challenge: challenge)
        }
    }
}

extension View {
    /// 第 order 块的入场：appeared 变成 true 时往上淡入，一块比一块晚一点
    fileprivate func entrance(_ order: Int, _ appeared: Bool) -> some View {
        opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : entranceRise)
            .animation(.timingCurve(0.2, 0.7, 0.2, 1, duration: entranceItem).delay(Double(order) * entranceStagger), value: appeared)
    }
}

/// 登录首页：标志、名字，账号密码，记住密码，登录，下面换邮箱、短信登录。note 是为什么来登录页（比如登录已失效），红字放在名字下面
private struct PasswordStep: View {
    @ObservedObject var model: LoginModel
    let note: String?
    let appeared: Bool

    var body: some View {
        VStack(spacing: 0) {
            SeekXLogo().frame(width: logoWidth, height: logoHeight).padding(.top, 8)
            Text("SeekX").textStyle(.brandName).foregroundStyle(Theme.onSurface).padding(.top, 6).entrance(1, appeared)
            Group {
                if let note {
                    Text(note).textStyle(.bodySmall).foregroundStyle(Theme.destructive).multilineTextAlignment(.center).padding(.top, 8)
                } else {
                    Text("NodeSeek 第三方客户端").textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant).padding(.top, 4)
                }
            }
            .entrance(2, appeared)
            VStack(spacing: fieldGap) {
                FormField(text: $model.username, placeholder: "用户名 / 邮箱")
                    .keyboardType(.emailAddress)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                PasswordField(text: $model.password, placeholder: "密码")
                    .submitLabel(.done)
                    .onSubmit(model.submitPassword)
            }
            .padding(.top, 30)
            .entrance(3, appeared)
            TickRow(isOn: $model.rememberPassword) {
                Text("记住密码").textStyle(.bodyMedium).foregroundStyle(Theme.onSurface)
            }
            .minimumTapTarget()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
            .entrance(4, appeared)
            if let error = model.error {
                ErrorText(message: error).padding(.bottom, 6)
            }
            PrimaryButton("登录", working: model.busy, action: model.submitPassword)
                .padding(.top, 6)
                .entrance(5, appeared)
            HStack(spacing: 0) {
                PlainTextButton("邮箱动态验证", action: model.openEmail)
                PlainTextButton("短信动态验证", action: model.openSms)
            }
            .padding(.top, 10)
            .entrance(6, appeared)
        }
    }
}

/// 登录首页最底下：没有账号去注册，几种登录都走不通时在网页中登录；字大放不下时后一个换到下一行
private struct LoginFooter: View {
    let onWeb: (WebSignIn) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { register; web }
            VStack(spacing: 0) { register; web }
        }
        .padding(.bottom, 12)
    }

    private var register: some View {
        HStack(spacing: 0) {
            Text("没有账号？").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
            PlainTextButton("注册") { onWeb(.register) }
        }
    }

    private var web: some View {
        PlainTextButton("在网页中登录") { onWeb(.signIn) }
    }
}

/// 一步的大标题和下面一句说明
private struct StepTitle: View {
    let title: String
    let hint: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).textStyle(.headlineSmall).foregroundStyle(Theme.onSurface).padding(.top, 14)
            Text(hint).textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant).padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 两步验证：6 个格子，填满自己提交；站点给了改用邮箱的入口时下面多一行
private struct TwoFactorStep: View {
    @ObservedObject var model: LoginModel

    var body: some View {
        VStack(spacing: 0) {
            StepTitle(title: "两步验证", hint: "打开验证器，输入 \(model.username) 的 6 位数字")
            CodeBoxes(code: $model.otp, failed: model.error != nil, onFilled: model.submitOtp).padding(.top, 22)
            if let error = model.error { ErrorText(message: error) }
            PrimaryButton("确认", working: model.busy, action: model.submitOtp)
                .disabled(model.otp.count != otpLength)
                .padding(.top, 18)
            if model.emailFallback != nil {
                PlainTextButton("忘记两步验证？用邮箱登录", action: model.useEmailInstead).padding(.top, 8)
            }
        }
    }
}

/// 邮箱验证码登录：自己选的要填邮箱，发码按钮在邮箱框里；站点带过来邮箱的只填验证码，发码按钮在验证码框里，发到哪个邮箱打码写在上面；发码的结果写在验证码框下面
private struct EmailStep: View {
    @ObservedObject var model: LoginModel
    @ObservedObject var code: EmailCode
    let fixedEmail: String?
    let required: Bool

    var body: some View {
        VStack(spacing: 0) {
            if let fixedEmail {
                if required {
                    StepTitle(title: "验证邮箱", hint: "站点要求这次登录验证邮箱，验证码会发到 \(maskedEmail(fixedEmail))")
                } else {
                    StepTitle(title: "用邮箱登录", hint: "验证码会发到 \(maskedEmail(fixedEmail))")
                }
            } else {
                StepTitle(title: "邮箱动态验证", hint: "用账号绑定的邮箱收验证码登录")
            }
            VStack(spacing: fieldGap) {
                if fixedEmail == nil {
                    FormField(text: $model.email, placeholder: "邮箱") {
                        EmailCodeSendButton(code: code, onSend: model.sendEmailCode)
                    }
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    VStack(spacing: 0) {
                        FormField(text: $code.code, placeholder: "验证码")
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                        EmailCodeNote(code: code)
                    }
                } else {
                    EmailCodeField(code: code, onSend: model.sendEmailCode)
                }
            }
            .padding(.top, 22)
            if let error = model.error { ErrorText(message: error) }
            PrimaryButton("登录", working: model.busy, action: model.submitEmailCode)
                .disabled(code.code.trimmingCharacters(in: .whitespaces).isEmpty)
                .padding(.top, 18)
        }
    }
}

/// 短信动态验证：填手机号，用这个手机把 challenge 的内容发到站点的号码，再问站点收到没有
private struct SmsStep: View {
    @ObservedObject var model: LoginModel
    let challenge: SmsChallenge
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            StepTitle(title: "短信动态验证", hint: "用账号绑定的手机号发一条短信来验证")
            HStack(spacing: 10) {
                FormField(text: $model.countryCode, icon: Image(icon: .add)).frame(width: countryCodeWidth)
                FormField(text: $model.phone, placeholder: "手机号").textContentType(.telephoneNumber)
            }
            .keyboardType(.phonePad)
            .padding(.top, 22)
            VStack(alignment: .leading, spacing: 10) {
                Text("用这个手机号把下面的内容发出去").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
                value("内容", challenge.content)
                value("发到", challenge.receiver)
                CapsuleButton("去发短信", fills: true) {
                    let number = "+\(challenge.receiverCountryCode)\(challenge.receiverNumber)"
                    let body = challenge.content.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                    guard let url = URL(string: "sms:\(number)&body=\(body)") else { return }
                    openURL(url) { opened in if !opened { model.toasts.show(.failed(noSmsApp)) } }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.fill, in: RoundedRectangle(cornerRadius: smsCardRadius))
            .padding(.top, 14)
            if model.busy {
                HStack(spacing: 10) {
                    ArcSpinner(size: spinnerSize, color: Theme.primary.color)
                    Text("正在核对，最多 1 分钟").textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity, minHeight: 50)
                .padding(.top, 16)
            } else {
                if let error = model.error { ErrorText(message: error).padding(.top, 8) }
                PrimaryButton("我已发送", action: model.checkSms).padding(.top, 12)
            }
            if challenge.receiverCountryCode != model.countryCode.filter(\.isNumber) {
                Text("发往境外的号码，按运营商的国际短信收费")
                    .textStyle(.labelSmall)
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
            }
        }
    }

    /// 短信卡片里的一行：左边小字说明，中间是要发的内容或号码，右边复制
    private func value(_ label: String, _ text: String) -> some View {
        HStack(spacing: 0) {
            Text(label).textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant).frame(width: 48, alignment: .leading)
            Text(text).textStyle(.titleMedium).foregroundStyle(Theme.onSurface).frame(maxWidth: .infinity, alignment: .leading)
            PlainIconButton("复制\(label)", action: { Clipboard.copy(text, toasts: model.toasts) }) {
                Image(icon: .copy).sized(copyIcon).foregroundStyle(Theme.primary)
            }
        }
    }
}

/// 填验证码的一排格子：只收数字，最多 length 位，填满时调 onFilled；failed 时格子描红
private struct CodeBoxes: View {
    @Binding var code: String
    let failed: Bool
    let onFilled: () -> Void
    var length = otpLength
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($focused)
                .opacity(0.01)
                .frame(width: 1, height: 1)
            HStack(spacing: 0) {
                ForEach(0..<length, id: \.self) { i in
                    if i > 0 { Spacer(minLength: 0) }
                    box(i)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onAppear { focused = true }
        .onChange(of: code) { typed in
            let digits = String(typed.filter(\.isNumber).prefix(length))
            if digits != typed { code = digits }
            if digits.count == length { onFilled() }
        }
    }

    private func box(_ index: Int) -> some View {
        let characters = Array(code)
        let edge: ThemeColor? = failed ? Theme.destructive : (index == characters.count ? Theme.primary : nil)
        return Text(index < characters.count ? String(characters[index]) : "")
            .textStyle(.titleLarge)
            .foregroundStyle(Theme.onSurface)
            .frame(width: codeBoxWidth, height: codeBoxHeight)
            .background(Theme.fill, in: RoundedRectangle(cornerRadius: codeBoxRadius))
            .overlay {
                if let edge {
                    RoundedRectangle(cornerRadius: codeBoxRadius).strokeBorder(edge, lineWidth: failed ? 1.5 : 2)
                }
            }
    }
}
