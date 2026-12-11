import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 表单里输入框之间的距离
private let fieldGap: CGFloat = 10

/// 改密码时用什么验证身份：原密码，或者发到绑定邮箱的验证码
private enum PasswordProof: CaseIterable {
    case password, email

    var label: String {
        switch self {
        case .password: "密码验证"
        case .email: "邮箱验证"
        }
    }
}

/// 确定按钮上面写的原因：照网页先做的检查没过，或者站点不接受、网络出错
private enum PasswordError: Equatable {
    case check(PasswordProblem)
    case failed(String)
}

/// 改密码的表单，照网页设置页的"修改密码"：选一种验证身份的方式，填新密码两遍，交之前照网页检查；邮箱验证码发到绑定的邮箱。
/// 发验证码的结果写在验证码框下面，交不了的原因写在确定按钮上面，改成了弹提示。
/// 页面出现时（`open`）读绑定的邮箱，并打开一份人机验证令牌提前在后台验证，页面没了时一起关掉
@Observable
final class PasswordForm {
    let toasts = ToastState()
    var oldPassword = ""
    var password = ""
    var again = ""
    fileprivate var proof = PasswordProof.password
    fileprivate private(set) var error: PasswordError?
    private(set) var submitting = false

    /// 发到绑定邮箱的验证码
    @ObservationIgnored private(set) var code: EmailCode!

    @ObservationIgnored private let security: AccountSecurity
    @ObservationIgnored private let verification: HumanVerification
    @ObservationIgnored private var tokens: VerificationTokens?

    init(forum: Forum) {
        security = forum.accountSecurity
        verification = forum.verification
        code = EmailCode { [weak self] address in
            guard let self, let tokens else { throw CancellationError() }
            try await security.sendEmailCode(tokens, to: address, use: .password)
        }
    }

    isolated deinit {
        tokens?.close()
    }

    /// 新密码不合要求：把要求那一行标红，不在按钮上面再写一遍
    var ruleBroken: Bool { error == .check(.ruleBroken) }

    /// 写在确定按钮上面的原因
    var errorText: String? {
        switch error {
        case .check(let problem): ruleBroken ? nil : problem.message
        case .failed(let reason): reason
        case nil: nil
        }
    }

    func open() {
        guard tokens == nil else { return }
        tokens = verification.openTokens()
        loadEmail()
    }

    fileprivate func choose(_ next: PasswordProof) {
        proof = next
        error = nil
        if next == .email, case .failed = security.email { loadEmail() }
    }

    /// 还不知道或者上次没读到绑定的邮箱时读一次
    func loadEmail() {
        Task { [security] in await security.ensureEmail() }
    }

    func sendCode() {
        guard case .known(let address?) = security.email else { return }
        error = nil
        code.send(address)
    }

    func submit() {
        guard !submitting else { return }
        let problem = switch proof {
        case .password: NodeSeek.passwordProblem(oldPassword: oldPassword, password: password, again: again)
        case .email: NodeSeek.passwordByEmailProblem(code: code.code, password: password, again: again)
        }
        error = problem.map(PasswordError.check)
        guard problem == nil else { return }
        submitting = true
        Task { [weak self, security, proof, oldPassword, password, code = code.code] in
            do {
                switch proof {
                case .password: try await security.changePassword(old: oldPassword, new: password)
                case .email: try await security.changePasswordByEmail(code: code, new: password)
                }
                self?.changed()
            } catch {
                if !(error is CancellationError) { self?.error = .failed(error.userMessage) }
            }
            self?.submitting = false
        }
    }

    private func changed() {
        oldPassword = ""
        password = ""
        again = ""
        code.code = ""
        toasts.show(.done(NodeSeek.passwordChanged))
    }
}

/// 修改密码页，照网页设置页的"修改密码"：选密码验证或邮箱验证，新密码填两遍，交不了的原因写在确定上面
public struct ChangePasswordScreen: View {
    private let forum: Forum
    @ObservedObject private var accountSecurity: AccountSecurity
    private let onBack: () -> Void
    @State private var form: PasswordForm
    @State private var scrolled = false

    public init(forum: Forum, onBack: @escaping () -> Void) {
        self.forum = forum
        accountSecurity = forum.accountSecurity
        self.onBack = onBack
        _form = State(initialValue: PasswordForm(forum: forum))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("修改密码").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                VStack(alignment: .leading, spacing: 0) {
                    FormCaption(text: "验证身份").padding(.top, 12)
                    Segmented(PasswordProof.allCases, selected: Binding(get: { form.proof }, set: { form.choose($0) }), fills: true, label: { $0.label })
                    Spacer().frame(height: fieldGap)
                    switch form.proof {
                    case .password: PasswordField(text: $form.oldPassword, placeholder: "原密码")
                    case .email: EmailProof(form: form, email: accountSecurity.email)
                    }
                    FormCaption(text: "新密码").padding(.top, 20)
                    PasswordField(text: $form.password, placeholder: "新密码")
                    Spacer().frame(height: fieldGap)
                    PasswordField(text: $form.again, placeholder: "确认新密码")
                    Text(NodeSeek.passwordHint)
                        .textStyle(.bodySmall)
                        .foregroundStyle(form.ruleBroken ? Theme.destructive : Theme.onSurfaceVariant)
                        .padding(.leading, 4)
                        .padding(.top, 8)
                    VStack(spacing: 8) {
                        FormResult(error: form.errorText, done: nil)
                        PrimaryButton("确定", working: form.submitting, action: form.submit)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 16)
                .pageWidth()
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(form.toasts) }
        .task { form.open() }
    }
}

/// 用邮箱验证码验证身份：读绑定的邮箱时转圈，读不到写原因可以重试，没绑定时说明，有邮箱时是验证码框和发送按钮，下面写会发到哪、发码的结果
private struct EmailProof: View {
    let form: PasswordForm
    let email: BoundEmail

    var body: some View {
        switch email {
        case .unknown:
            ListLoading().frame(maxWidth: .infinity)
        case .failed(let reason):
            ListNote(reason, action: "重试", perform: form.loadEmail).frame(maxWidth: .infinity)
        case .known(nil):
            Text("还没绑定邮箱，绑定后才能用邮箱验证")
                .textStyle(.bodyMedium)
                .foregroundStyle(Theme.onSurfaceVariant)
                .padding(4)
        case .known(let address?):
            EmailCodeField(code: form.code, onSend: form.sendCode, note: "验证码会发到 \(maskedEmail(address))")
        }
    }
}
