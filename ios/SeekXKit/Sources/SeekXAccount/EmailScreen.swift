import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 表单里输入框之间的距离
private let fieldGap: CGFloat = 10

/// 改邮箱的表单，照网页：交之前先看验证码再看密码，没过的原因是网页的原话。发验证码的结果写在验证码框下面，交不了的原因写在确定按钮上面，改成了弹提示。
/// 页面出现时（`open`）读绑定的邮箱，并打开一份人机验证令牌提前在后台验证，页面没了时一起关掉
@Observable
final class EmailForm {
    let toasts = ToastState()
    var newEmail = ""
    var password = ""

    /// 写在确定按钮上面的原因
    private(set) var errorText: String?
    private(set) var submitting = false

    /// 发到新邮箱的验证码
    @ObservationIgnored private(set) var code: EmailCode!

    @ObservationIgnored private let security: AccountSecurity
    @ObservationIgnored private let verification: HumanVerification
    @ObservationIgnored private var tokens: VerificationTokens?

    init(forum: Forum) {
        security = forum.accountSecurity
        verification = forum.verification
        code = EmailCode { [weak self] address in
            guard let self, let tokens else { throw CancellationError() }
            try await security.sendEmailCode(tokens, to: address, use: .email)
        }
    }

    isolated deinit {
        tokens?.close()
    }

    func open() {
        guard tokens == nil else { return }
        tokens = verification.openTokens()
        loadEmail()
    }

    /// 还不知道或者上次没读到时读一次
    func loadEmail() {
        Task { [security] in await security.ensureEmail() }
    }

    func sendCode() {
        errorText = nil
        code.send(newEmail)
    }

    func submit() {
        guard !submitting else { return }
        let problem = NodeSeek.emailProblem(code: code.code, password: password)
        errorText = problem?.message
        guard problem == nil else { return }
        submitting = true
        Task { [weak self, security, newEmail, password, code = code.code] in
            do {
                try await security.changeEmail(newEmail, code: code, password: password)
                self?.changed()
            } catch {
                if !(error is CancellationError) { self?.errorText = error.userMessage }
            }
            self?.submitting = false
        }
    }

    private func changed() {
        newEmail = ""
        password = ""
        code.code = ""
        toasts.show(.done(NodeSeek.emailChanged))
    }
}

/// 邮箱页，照网页设置页"联系方式"的改邮箱：上面写打了码的现在绑定的邮箱，下面填新邮箱、发到新邮箱的验证码和账户密码，交不了的原因写在确定上面
public struct EmailScreen: View {
    private let forum: Forum
    @ObservedObject private var accountSecurity: AccountSecurity
    private let onBack: () -> Void
    @State private var form: EmailForm
    @State private var scrolled = false

    public init(forum: Forum, onBack: @escaping () -> Void) {
        self.forum = forum
        accountSecurity = forum.accountSecurity
        self.onBack = onBack
        _form = State(initialValue: EmailForm(forum: forum))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("邮箱").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                VStack(spacing: 0) {
                    switch accountSecurity.email {
                    case .unknown:
                        ListLoading().padding(.top, 24)
                    case .failed(let reason):
                        ListNote(reason, action: "重试", perform: form.loadEmail).padding(.top, 24)
                    case .known(let address):
                        if let address {
                            GroupCard { ValueRow("当前邮箱", value: maskedEmail(address)) }
                                .padding(.top, 12)
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            FormCaption(text: address == nil ? "添加邮箱" : "修改邮箱").padding(.top, 20)
                            FormField(text: $form.newEmail, placeholder: "新邮箱")
                                .keyboardType(.emailAddress)
                                .textContentType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            Spacer().frame(height: fieldGap)
                            EmailCodeField(code: form.code, onSend: form.sendCode)
                            FormCaption(text: "为确保是用户本人，请输入密码").padding(.top, 20)
                            PasswordField(text: $form.password, placeholder: "密码")
                            VStack(spacing: 8) {
                                FormResult(error: form.errorText, done: nil)
                                PrimaryButton("确定", working: form.submitting, action: form.submit)
                            }
                            .padding(.top, 16)
                            .padding(.bottom, 24)
                        }
                        .padding(.horizontal, 16)
                        .pageWidth()
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(form.toasts) }
        .task { form.open() }
    }
}
