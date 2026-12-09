import SeekXUI
import SwiftUI
import UIKit
import UserNotifications

/// 手机让不让 app 发通知，和点"开启"要做的事
enum NotificationAccess {
    /// 手机现在让不让 app 发通知
    static func allowed() async -> Bool {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: true
        default: false
        }
    }

    /// 点了"开启"：还没问过时弹系统问要不要允许通知的框；问过了（拒绝过，或在系统设置里关掉了）打开系统里 SeekX 的通知设置
    static func enable(openURL: OpenURLAction) async {
        let center = UNUserNotificationCenter.current()
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        } else {
            openSettings(openURL)
        }
    }

    /// 打开系统里 SeekX 的通知设置：总开关和铃声、横幅、锁屏都在那里
    static func openSettings(_ openURL: OpenURLAction) {
        guard let settings = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        openURL(settings)
    }
}

/// 手机让不让 app 发通知，页面显示时和每次回到前台时重新读：用户可能刚在系统的框里选了，或者去系统设置里改过
struct NotificationsAllowed: ViewModifier {
    @Binding var allowed: Bool
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.task(id: scenePhase) {
            if scenePhase == .active { allowed = await NotificationAccess.allowed() }
        }
    }
}

private let tipCorner: CGFloat = 16

/// 通知没开时的一条提示："开启"，onClose 不为 nil 时最右边有关掉的叉；有 detail 时 text 是粗体的标题，detail 是下面一行小一号的说明
struct NotificationTip: View {
    let text: String
    var detail: String?
    let onEnable: () -> Void
    var onClose: (() -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(text).textStyle(.bodyMedium).fontWeight(detail != nil ? .semibold : .regular).foregroundStyle(Theme.onNoticeTile)
                if let detail {
                    Text(detail).textStyle(.bodySmall).foregroundStyle(Theme.onNoticeTileVariant)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 10)
            CapsuleButton("开启", size: .small, look: .solid, action: onEnable)
            if let onClose {
                PlainIconButton("不再提示", action: onClose) {
                    Image(icon: .close).sized(18).foregroundStyle(Theme.onNoticeTile)
                }
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, onClose != nil ? 4 : 12)
        .padding(.vertical, detail != nil ? 12 : 6)
        .background(Theme.noticeTile, in: RoundedRectangle(cornerRadius: tipCorner))
        .padding(.horizontal, groupCardMargin)
        .pageWidth()
    }
}
