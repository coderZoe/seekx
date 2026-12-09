import SeekXData
import SeekXMessages
import SwiftUI

/// app 的入口：数据层和系统通知在这里建一份，系统在后台叫醒 app 查新消息时也用它们
@main
struct SeekXApp: App {
    private let forum: Forum
    private let notifications: MessageNotifications

    init() {
        let forum = Forum()
        self.forum = forum
        notifications = MessageNotifications(forum: forum)
    }

    var body: some Scene {
        WindowGroup {
            AppRoot(forum: forum, notifications: notifications)
        }
        .backgroundTask(.appRefresh(inboxCheckTask)) { [notifications] in
            await notifications.checkInBackground()
            await notifications.schedule()
        }
    }
}
