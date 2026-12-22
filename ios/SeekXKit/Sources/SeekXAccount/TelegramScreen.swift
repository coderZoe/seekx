import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI
import WebKit

/// "解除绑定"那一行多高，和"我"页的退出登录一样
private let unbindRowHeight: CGFloat = 52

/// Telegram 的授权页占窗口高度的多少，填手机号时上面还露出一点原来的页面
private let authPageHeight: CGFloat = 0.75

/// 没绑定时的说明，网页的原话
private let unboundNote = "暂未绑定 Telegram，绑定 Telegram 后可以及时提醒未读消息"

/// Telegram 页的数据：进来时还不知道绑没绑就读一次；绑定和解绑同时只做一件，结果用网页的原话提示。
/// 离开页面就是不绑了，已经发出的照样做完
final class TelegramModel: ObservableObject {
    let toasts = ToastState()
    @Published private(set) var working = false

    private let security: AccountSecurity

    init(security: AccountSecurity) {
        self.security = security
    }

    isolated deinit {
        security.closeTelegramAuth()
    }

    func load() {
        Task { [security] in await security.ensureTelegram() }
    }

    func bind() {
        guard !working else { return }
        working = true
        Task { [weak self, security] in
            do {
                if try await security.bindTelegram() { self?.toasts.show(.done(NodeSeek.telegramBound)) }
            } catch {
                if !(error is CancellationError) { self?.toasts.show(.failed(error.userMessage)) }
            }
            self?.working = false
        }
    }

    func closeAuth() {
        security.closeTelegramAuth()
    }

    func unbind() {
        guard !working else { return }
        working = true
        Task { [weak self, security] in
            do {
                try await security.unbindTelegram()
                self?.toasts.show(.done(NodeSeek.telegramUnbound))
            } catch {
                if !(error is CancellationError) { self?.toasts.show(.failed(error.userMessage)) }
            }
            self?.working = false
        }
    }
}

/// Telegram 提醒，照网页设置页"联系方式"里的 Telegram：没绑定时是网页的说明和"立即绑定"，
/// 绑定时 Telegram 的授权页从底部升起，授权完自己收起；绑了以后照邮箱页的"当前邮箱"一行写 Telegram 账号的名字，下面是"解除绑定"，解绑前先确认
public struct TelegramScreen: View {
    @ObservedObject private var security: AccountSecurity
    private let onBack: () -> Void
    @StateObject private var model: TelegramModel
    @State private var confirmingUnbind = false
    @State private var scrolled = false

    public init(forum: Forum, onBack: @escaping () -> Void) {
        security = forum.accountSecurity
        self.onBack = onBack
        _model = StateObject(wrappedValue: TelegramModel(security: forum.accountSecurity))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("Telegram").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                VStack(spacing: 0) {
                    switch security.telegram {
                    case .unknown:
                        ListLoading().padding(.top, 24)
                    case .failed(let reason):
                        ListNote(reason, action: "重试", perform: model.load).padding(.top, 24)
                    case .unbound:
                        VStack(spacing: 20) {
                            Text(unboundNote)
                                .textStyle(.bodyLarge)
                                .foregroundStyle(Theme.onSurfaceVariant)
                                .multilineTextAlignment(.center)
                            PrimaryButton("立即绑定", working: model.working, action: model.bind)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 28)
                        .pageWidth()
                    case .bound(let name):
                        GroupCard { ValueRow("Telegram 账号", value: name.flatMap { $0.isEmpty ? nil : $0 } ?? "已绑定") }
                            .padding(.top, 12)
                        GroupCard {
                            Button { confirmingUnbind = true } label: {
                                Text("解除绑定")
                                    .textStyle(.bodyLarge)
                                    .foregroundStyle(Theme.destructive)
                                    .frame(maxWidth: .infinity, minHeight: unbindRowHeight)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.highlight)
                            .disabled(model.working)
                        }
                        .padding(.top, groupCardGap)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(model.toasts) }
        .task { model.load() }
        .modal(item: Binding(get: { security.telegramAuthPage }, set: { if $0 == nil { model.closeAuth() } })) { page in
            AuthPanel(page: page)
        }
        .modal(isPresented: $confirmingUnbind) {
            ActionPanel(message: "解除绑定后，有未读消息时不再通过 Telegram 提醒", actions: [DialogAction("解除绑定", destructive: true, action: model.unbind)])
        }
    }
}

/// 从底部升起的面板，里面是 Telegram 自己的授权页；关掉面板就是不绑了
private struct AuthPanel: View {
    let page: WKWebView
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        PagePanel(heightFraction: authPageHeight) {
            HStack(spacing: 0) {
                PlainIconButton("关闭", action: { modal.dismiss() }) { Image(icon: .close) }
                Text("绑定 Telegram")
                    .textStyle(.titleMedium)
                    .foregroundStyle(Theme.onSurface)
                    .frame(maxWidth: .infinity)
                // 和左边的关闭一样宽，标题才在正中
                Color.clear.frame(width: 48, height: 48)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            WebPage(view: page)
        }
    }
}
