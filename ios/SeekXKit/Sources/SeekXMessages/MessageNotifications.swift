import BackgroundTasks
import Combine
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI
import UIKit
import UserNotifications

/// 后台查看在系统里的名字，app 的 Info.plist 里登记过
public let inboxCheckTask = "com.coderzoe.seekx.inbox-check"

/// 通知里带着的：去哪一种，私信那一个人的 uid 和名字，这一条有几条消息
nonisolated private let openKey = "open"
nonisolated private let uidKey = "uid"
nonisolated private let nameKey = "name"
nonisolated private let countKey = "count"
nonisolated private let openChat = "chat"
nonisolated private let openMessages = "messages"

/// 一种消息的通知编号：同一种只有一条通知，有新的时换掉
private extension InboxKind {
    var identifier: String { rawValue }

    /// 提醒方式：评论和@、私信、系统通知有声音；赞和鸡腿、关注的人只进通知中心、不响、不点亮屏幕
    var interruption: UNNotificationInterruptionLevel {
        switch self {
        case .comments, .chats, .system: .active
        case .reactions, .following: .passive
        }
    }
}

/// 手机的系统通知：登录着时后台大约每 `backgroundCheckInterval` 查一次当前账号的新消息（间隔最终由系统定），一种消息一条通知；
/// 在 app 里看过的那一种收掉，设置里关掉的那一种收掉，换账号、退出时全部收掉。横幅、锁屏、声音由系统按 app 的通知设置管，
/// app 图标上的数是还留着的通知里一共几条
public final class MessageNotifications: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    /// 点开的通知要去的地方，外壳打开它以后调 `handled`
    @Published public private(set) var opened: NotificationTarget?

    private let forum: Forum
    private let center = UNUserNotificationCenter.current()

    public init(forum: Forum) {
        self.forum = forum
        super.init()
        center.delegate = self
    }

    /// 打开了 opened 那一页
    public func handled() {
        opened = nil
    }

    /// 后台查看运行一次（系统的后台刷新里调）：通知没被允许时不查；查到了就照每种消息换掉或收掉通知，有没提醒过的才响，设置里关掉的那几种不发
    public func checkInBackground() async {
        guard await NotificationAccess.allowed() else { return }
        guard let alerts = await forum.inboxAlerts.check() else { return }
        let contents = forum.notices.floors.contents
        let muted = forum.settings.mutedKinds
        for alert in alerts {
            if alert.items.isEmpty || muted.contains(alert.kind) {
                center.removeDeliveredNotifications(withIdentifiers: [alert.kind.identifier])
            } else if alert.fresh > 0 {
                await post(alert, alert.content(contents))
            }
        }
        await updateBadge()
    }

    /// 排上下一次后台查看：登录着时退到后台、每次查完调；系统决定什么时候真的运行
    public func schedule() {
        guard forum.sessionStore.session.user != nil else { return }
        let request = BGAppRefreshTaskRequest(identifier: inboxCheckTask)
        request.earliestBeginDate = .now.addingTimeInterval(backgroundCheckInterval)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            Diagnostics.failed("排后台查看", error)
        }
    }

    /// 换了账号或退出：收掉所有通知，不再排后台查看；登录着的新账号等退到后台时再排
    public func accountChanged() {
        center.removeAllDeliveredNotifications()
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: inboxCheckTask)
        Task { await updateBadge() }
    }

    /// 这几种消息不用再提醒了（在 app 里都看过、设置里关掉了）：收掉它们的通知
    public func clear(_ kinds: Set<InboxKind>) {
        guard !kinds.isEmpty else { return }
        center.removeDeliveredNotifications(withIdentifiers: kinds.map(\.identifier))
        Task { await updateBadge() }
    }

    /// 发出 alert 这一种的通知，发出去了记下提醒过
    private func post(_ alert: InboxAlert, _ content: NotificationContent) async {
        let kind = alert.kind
        let notification = UNMutableNotificationContent()
        notification.title = content.title
        notification.body = content.body
        notification.threadIdentifier = kind.identifier
        notification.interruptionLevel = kind.interruption
        notification.sound = kind.interruption == .passive ? nil : .default
        notification.userInfo = userInfo(content)
        if let uid = content.avatar, let attachment = await avatar(uid) {
            notification.attachments = [attachment]
        }
        let request = UNNotificationRequest(identifier: kind.identifier, content: notification, trigger: nil)
        do {
            try await center.add(request)
            forum.inboxAlerts.markAlerted(alert)
        } catch {
            Diagnostics.failed("发通知", error)
        }
    }

    /// 通知里带着的：点开去哪，和这一条有几条消息（算图标上的数用）
    private func userInfo(_ content: NotificationContent) -> [String: Any] {
        var info: [String: Any] = [countKey: content.count]
        switch content.target {
        case .notices(let tab): info[openKey] = String(describing: tab)
        case .chat(let uid, let name):
            info[openKey] = openChat
            info[uidKey] = uid
            if let name { info[nameKey] = name }
        case .messages: info[openKey] = openMessages
        }
        return info
    }

    /// app 图标上的数：还留着的通知里一共几条消息
    private func updateBadge() async {
        let delivered = await center.deliveredNotifications()
        let total = delivered.reduce(0) { $0 + (($1.request.content.userInfo[countKey] as? Int) ?? 0) }
        try? await center.setBadgeCount(total)
    }

    /// 通知右边的头像：取到的图存成临时文件交给系统，取不到时没有
    private func avatar(_ uid: Int) async -> UNNotificationAttachment? {
        guard let picture = await forum.images.image(NodeSeek.avatarUrl(uid), maxPixelWidth: nil),
              let png = picture.still.pngData() else { return nil }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("avatar-\(uid)-\(UUID().uuidString).png")
        do {
            try png.write(to: file)
            return try UNNotificationAttachment(identifier: "avatar", url: file)
        } catch {
            Diagnostics.failed("通知头像", error)
            return nil
        }
    }

    /// 点开了一条通知：记下要去的地方，外壳去打开
    public nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let target = Self.target(open: info[openKey] as? String, uid: info[uidKey] as? Int, name: info[nameKey] as? String)
        await MainActor.run { opened = target }
    }

    /// app 在前台时不显示通知：前台时不查也不发，这里只会收到之前留下的
    public nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        []
    }

    private nonisolated static func target(open: String?, uid: Int?, name: String?) -> NotificationTarget? {
        switch open {
        case nil: nil
        case openChat: uid.map { .chat(uid: $0, name: name) }
        case openMessages: .messages
        case let tab?: NoticeTab.allCases.first { String(describing: $0) == tab }.map(NotificationTarget.notices)
        }
    }
}

extension View {
    /// 外壳挂上系统通知：app 在前台时看到的记成见过、看过的和关掉的那几种收掉通知，换账号时全部收掉，退到后台时排上后台查看
    public func messageNotifications(_ notifications: MessageNotifications, forum: Forum) -> some View {
        modifier(NotificationsWatch(notifications: notifications, forum: forum, sessionStore: forum.sessionStore, settings: forum.settings, inbox: forum.inboxSummary))
    }
}

private struct NotificationsWatch: ViewModifier {
    let notifications: MessageNotifications
    let forum: Forum
    @ObservedObject var sessionStore: SessionStore
    @ObservedObject var settings: Settings
    @ObservedObject var inbox: InboxSummary
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .task(id: scenePhase == .active) {
                let active = scenePhase == .active
                forum.inboxAlerts.foreground = active
                if active { await forum.inboxAlerts.watchSeen() }
            }
            .onChange(of: scenePhase) { phase in
                if phase == .background { notifications.schedule() }
            }
            .onChange(of: sessionStore.session.account?.uid) { _ in notifications.accountChanged() }
            .onAppear {
                notifications.clear(inbox.allRead)
                notifications.clear(settings.mutedKinds)
            }
            .onChange(of: inbox.allRead) { notifications.clear($0) }
            .onChange(of: settings.mutedKinds) { notifications.clear($0) }
    }
}
