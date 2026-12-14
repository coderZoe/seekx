import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let qrSize: CGFloat = 200
private let stepNumberSize: CGFloat = 22
private let pillRadius: CGFloat = 6

/// 藏着的密钥显示成这样，和网页一样不露长度
private let hiddenSecret = "*****"

/// 两步验证页的数据：刚启用时站点给的密钥、输的账户密码、交不了的原因；开没开由数据层记着
final class TwoFactorModel: ObservableObject {
    let toasts = ToastState()
    @Published var password = ""

    /// 刚启用时站点这一次给的密钥，显示加进验证器的两步时不为 nil
    @Published private(set) var secret: OtpSecret?

    @Published private(set) var error: String?
    @Published private(set) var working = false

    private let security: AccountSecurity

    init(security: AccountSecurity) {
        self.security = security
    }

    /// 还不知道或者上次没取到时取一次
    func load() {
        Task { [security] in await security.ensureTwoFactor() }
    }

    /// 启用：是用户自己要做的，页面关掉时已经发出的照样做完
    func enable() {
        guard !working else { return }
        error = nil
        working = true
        Task { [weak self, security, password] in
            do {
                let secret = try await security.enableOtp(password: password)
                self?.secret = secret
                self?.password = ""
            } catch {
                if !(error is CancellationError) { self?.error = error.userMessage }
            }
            self?.working = false
        }
    }

    /// 收起加进验证器的两步
    func finishSetup() {
        secret = nil
    }

    /// 关闭：和启用一样，已经发出的照样做完
    func disable() {
        guard !working else { return }
        error = nil
        working = true
        Task { [weak self, security, password] in
            do {
                try await security.disableOtp(password: password)
                self?.password = ""
                self?.toasts.show(.done("两步验证已关闭"))
            } catch {
                if !(error is CancellationError) { self?.error = error.userMessage }
            }
            self?.working = false
        }
    }
}

/// 两步验证页，照网页设置页的"双因素验证"：输账户密码启用或关闭，刚启用时显示加进验证器的两步
public struct TwoFactorScreen: View {
    private let forum: Forum
    @ObservedObject private var accountSecurity: AccountSecurity
    private let onBack: () -> Void
    @StateObject private var model: TwoFactorModel
    @State private var confirmingOff = false
    @State private var scrolled = false

    public init(forum: Forum, onBack: @escaping () -> Void) {
        self.forum = forum
        accountSecurity = forum.accountSecurity
        self.onBack = onBack
        _model = StateObject(wrappedValue: TwoFactorModel(security: forum.accountSecurity))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("两步验证").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                VStack(spacing: 0) {
                    switch accountSecurity.twoFactor {
                    case .unknown:
                        ListLoading().padding(.top, 24)
                    case .failed(let reason):
                        ListNote(reason, action: "重试", perform: model.load).padding(.top, 24)
                    case .off:
                        Lead(enabled: false)
                        PasswordStep(model: model) {
                            PrimaryButton("启用两步验证", working: model.working, action: model.enable)
                        }
                    case .on:
                        Lead(enabled: true)
                        if let secret = model.secret {
                            Setup(secret: secret, toasts: model.toasts)
                            PrimaryButton("我已加进验证器", action: model.finishSetup).formMargins()
                        } else {
                            PasswordStep(model: model) {
                                CapsuleButton("关闭两步验证", size: .large, look: .destructive, busy: model.working, fills: true) { confirmingOff = true }
                                    .disabled(model.password.isEmpty)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(model.toasts) }
        .task { model.load() }
        .modal(isPresented: $confirmingOff) {
            AlertDialog(
                title: "确定关闭两步验证？",
                message: "关闭后账户安全性会降低",
                actions: [DialogAction("取消"), DialogAction("关闭", destructive: true, action: model.disable)]
            )
        }
    }
}

extension View {
    /// 表单那一块左右和上下留的空：左右和卡片对齐，上下和卡片隔开
    fileprivate func formMargins() -> some View {
        padding(.horizontal, groupCardMargin)
            .padding(.top, 20)
            .padding(.bottom, 24)
            .pageWidth()
    }
}

/// 输账户密码的一组：密码框、交不了的原因、下面的按钮
private struct PasswordStep<Action: View>: View {
    @ObservedObject var model: TwoFactorModel
    @ViewBuilder let button: () -> Action

    var body: some View {
        VStack(spacing: 0) {
            PasswordField(text: $model.password, placeholder: "账户密码")
            if let error = model.error {
                ErrorText(message: error)
            }
            button().padding(.top, 16)
        }
        .animation(.easeInOut(duration: 0.2), value: model.error)
        .formMargins()
    }
}

/// 最上面一张卡：标题、开没开、一句说明（照网页原话缩短成一行）
private struct Lead: View {
    let enabled: Bool

    var body: some View {
        let accent = enabled ? Theme.greenAccent : Theme.greyAccent
        GroupCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("两步验证").textStyle(.titleMedium).foregroundStyle(Theme.onSurface)
                    Text(enabled ? "已启用" : "未启用")
                        .textStyle(.labelMedium)
                        .foregroundStyle(accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Theme.accentTile(accent), in: RoundedRectangle(cornerRadius: pillRadius))
                }
                Text("开启后，登录时会强制验证动态密码").textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, 12)
    }
}

/// 加进验证器的两步：扫二维码（下面一个直接在本机验证器里打开的按钮）、备份密钥（先藏着，能显示、复制），最后是网页那句提醒
private struct Setup: View {
    let secret: OtpSecret
    let toasts: ToastState
    @State private var shown = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupCard {
                VStack(alignment: .leading, spacing: 20) {
                    Step(number: 1, title: "扫描二维码", description: "使用 Google Authenticator, 1Password, Authy 等应用扫描.") {
                        QrCode(secret.uri, size: qrSize)
                        CapsuleButton("在本机验证器里打开") { openURL.outside(secret.uri, toasts: toasts) }
                            .padding(.top, 12)
                    }
                    Step(number: 2, title: "备份密钥（可选）", description: "你可以备份这个密钥，它的作用和上图的二维码相同") {
                        HStack(spacing: 0) {
                            Text(shown ? secret.secret : hiddenSecret)
                                .textStyle(.bodyMedium.fixedWidth)
                                .foregroundStyle(Theme.onSurface)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            PlainTextButton(shown ? "隐藏" : "显示") { shown.toggle() }
                            PlainTextButton("复制") { Clipboard.copy(secret.secret, toasts: toasts) }
                        }
                    }
                }
                .padding(16)
            }
            Text("下次登录时，需要提供使用你的验证器软件中的动态密码进一步验证")
                .textStyle(.bodySmall)
                .foregroundStyle(Theme.onSurfaceVariant)
                .padding(.horizontal, groupCardMargin + 4)
                .padding(.top, 8)
                .pageWidth()
        }
        .padding(.top, 16)
    }
}

/// 一步：左边圆圈里的序号，右边标题、说明和这一步的内容
private struct Step<Content: View>: View {
    let number: Int
    let title: String
    let description: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(verbatim: "\(number)")
                .textStyle(.labelMedium)
                .foregroundStyle(Theme.onPrimary)
                .frame(width: stepNumberSize, height: stepNumberSize)
                .background(Theme.primary, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).textStyle(.bodyLarge).fontWeight(.semibold).foregroundStyle(Theme.onSurface)
                Text(description).textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
                content().padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
