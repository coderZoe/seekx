import SeekXData
import SeekXUI
import SwiftUI

/// 第一张卡离标题栏多远，和 Telegram、邮箱这些设置页一样
private let topGap: CGFloat = 12

/// 消息通知的设置：通知整个被关掉时最上面一条提示；每种消息一个开关，关掉的那种不发；
/// 铃声、横幅和锁屏这些怎么提醒，点一行去系统里 SeekX 的通知设置；Telegram 提醒。focus 是设置搜索点进来时要闪的那一行
public struct NotificationSettingsScreen: View {
    private let forum: Forum
    @ObservedObject private var settings: Settings
    @ObservedObject private var accountSecurity: AccountSecurity
    private let focus: String?
    private let onBack: () -> Void
    private let onOpenTelegram: () -> Void
    @State private var allowed = true
    @State private var scrolled = false
    @Environment(\.openURL) private var openURL

    public init(forum: Forum, focus: String?, onBack: @escaping () -> Void, onOpenTelegram: @escaping () -> Void) {
        self.forum = forum
        settings = forum.settings
        accountSecurity = forum.accountSecurity
        self.focus = focus
        self.onBack = onBack
        self.onOpenTelegram = onOpenTelegram
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("消息通知").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { proxy in
                VStack(spacing: 0) {
                    if !allowed {
                        NotificationTip(text: "通知已关闭，收不到提醒") { Task { await NotificationAccess.enable(openURL: openURL) } }
                            .padding(.top, 8)
                    }
                    GroupCard {
                        ForEach(Array(InboxKind.allCases.enumerated()), id: \.element) { index, kind in
                            if index > 0 { SettingDivider() }
                            SwitchRow(kind.label, isOn: Binding(get: { !settings.mutedKinds.contains(kind) }, set: { settings.setNotified(kind, $0) }))
                        }
                    }
                    .padding(.top, topGap)
                    GroupCard {
                        ValueRow("铃声、横幅和锁屏", value: nil, action: { NotificationAccess.openSettings(openURL) })
                    }
                    .padding(.top, groupCardGap)
                    GroupCard {
                        ValueRow("Telegram 提醒", value: telegramLabel, action: onOpenTelegram)
                    }
                    .padding(.top, groupCardGap)
                }
                .padding(.bottom, 16)
                .settingFocus(focus.map { SettingFocusRequest(title: $0) }, proxy: proxy)
            }
        }
        .background(Theme.groupedBackground)
        .modifier(NotificationsAllowed(allowed: $allowed))
        .task { await forum.accountSecurity.ensureTelegram() }
    }

    private var telegramLabel: String? {
        switch accountSecurity.telegram {
        case .bound: "已绑定"
        case .unbound: "未绑定"
        case .unknown, .failed: nil
        }
    }
}
