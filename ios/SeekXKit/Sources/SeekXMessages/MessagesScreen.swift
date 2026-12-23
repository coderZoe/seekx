import Combine
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let entrySize: CGFloat = 52
private let entryIcon: CGFloat = 28
/// 入口方块的圆角是边长的三成
private let entryRadius: CGFloat = entrySize * 0.3
private let rowAvatar: CGFloat = 48
private let unreadDot: CGFloat = 8

/// 私信列表还在取时画几行占位，最后一句那行占多宽
private let conversationBones = 6
private let previewBone: CGFloat = 0.7

/// 消息页：对话和通知由 `Chats`、`Notices` 保持最新，这里只在还没取过时取一次，以及用户下拉时重新取
final class MessagesModel: ObservableObject {
    @Published private(set) var error: String?

    private let notices: Notices
    private let chats: Chats
    private var loading: Task<Void, Never>?
    private var round = 0

    init(notices: Notices, chats: Chats) {
        self.notices = notices
        self.chats = chats
    }

    /// 登录着的账号打开这一页、换了账号时调：对话和通知还没取过的取一次，上一次没取完的不要了
    func open() {
        loading?.cancel()
        start { [chats, notices] in
            try await chats.ensureLoaded()
            try await notices.ensureLoaded()
        }
    }

    /// 下拉刷新：正在取时等它取完，不然重新取一遍，取完才返回。已经都有内容时没取到，内容不动，在 toasts 里提示一句
    func pull(toasts: ToastState) async {
        if loading == nil {
            start(toasts: toasts) { [chats, notices] in
                try await chats.refresh()
                try await notices.refresh()
            }
        }
        await loading?.value
    }

    private func start(toasts: ToastState? = nil, _ work: @escaping () async throws -> Void) {
        error = nil
        round += 1
        let current = round
        loading = Task { [weak self, chats, notices] in
            do {
                try await work()
            } catch {
                guard !Task.isCancelled else { return }
                if let toasts, chats.conversations != nil, notices.lists.loaded {
                    toasts.show(.failed(error.userMessage))
                } else {
                    self?.error = error.userMessage
                }
            }
            if self?.round == current { self?.loading = nil }
        }
    }
}

/// 什么时候要看看有没有还没取过的：页面出现、登录或换了账号（换了账号时对话和通知都回到还没取过）
private struct OpenKey: Equatable {
    let shown: Bool
    let uid: Int?
}

/// 下面列表的一行：真人私信，或者放其他系统通知的那一行
private enum InboxRow: Identifiable {
    case chat(ChatSummary)
    case system(latest: SystemNotice?, unread: Int)

    var id: String {
        switch self {
        case .chat(let summary): "chat-\(summary.conversation.peer.uid ?? summary.conversation.lastId)"
        case .system: "system"
        }
    }

    var time: Date? {
        switch self {
        case .chat(let summary): summary.conversation.time
        case .system(let latest, _): latest?.time
        }
    }
}

/// 消息页：三个通知入口，下面是私信和系统通知，按时间排列；没登录时只有去登录。手机不让发通知、也没点叉时最上面提示打开消息通知。
/// active 是底部栏正停在这一格；页面重新出现（切到这一格、从后面的页面回来）和换了账号时，还没取过的对话和通知取一次
public struct MessagesScreen: View {
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var settings: Settings
    @ObservedObject private var notices: Notices
    @ObservedObject private var chats: Chats
    private let toasts: ToastState
    private let active: Bool
    private let onLogin: () -> Void
    private let onOpenNotices: (NoticeTab) -> Void
    private let onOpenChat: (_ uid: Int, _ name: String?) -> Void
    private let onFindMembers: () -> Void
    @StateObject private var model: MessagesModel
    @State private var scrolled = false
    @State private var visible = false
    @State private var notificationsAllowed = true
    @Environment(\.openURL) private var openURL

    public init(
        forum: Forum,
        toasts: ToastState,
        active: Bool,
        onLogin: @escaping () -> Void,
        onOpenNotices: @escaping (NoticeTab) -> Void,
        onOpenChat: @escaping (_ uid: Int, _ name: String?) -> Void,
        onFindMembers: @escaping () -> Void
    ) {
        sessionStore = forum.sessionStore
        settings = forum.settings
        notices = forum.notices
        chats = forum.chats
        self.toasts = toasts
        self.active = active
        self.onLogin = onLogin
        self.onOpenNotices = onOpenNotices
        self.onOpenChat = onOpenChat
        self.onFindMembers = onFindMembers
        _model = StateObject(wrappedValue: MessagesModel(notices: forum.notices, chats: forum.chats))
    }

    public var body: some View {
        let session = sessionStore.session
        let loggedIn = session.user != nil
        VStack(spacing: 0) {
            TopBar(lined: loggedIn && scrolled) {
                Text("消息").textStyle(.titleLarge)
            } actions: {
                if loggedIn {
                    PlainIconButton("找人", action: onFindMembers) { Image(icon: .add) }
                }
            }
            if loggedIn {
                RefreshScroll(scrolled: $scrolled, refresh: { await model.pull(toasts: toasts) }) { _ in
                    if !notificationsAllowed, !settings.notificationTipClosed {
                        NotificationTip(text: "打开消息通知", detail: "有人回复你、给你发私信时提醒你") {
                            Task { await NotificationAccess.enable(openURL: openURL) }
                        } onClose: {
                            settings.closeNotificationTip()
                        }
                        .padding(.top, 8)
                    }
                    InboxList(
                        conversations: chats.conversations,
                        notices: notices.lists,
                        error: model.error,
                        onOpenNotices: onOpenNotices,
                        onOpenChat: onOpenChat
                    )
                }
            } else {
                LoggedOut(expired: session.account != nil, onLogin: onLogin)
            }
        }
        .background(Theme.surface)
        .modifier(NotificationsAllowed(allowed: $notificationsAllowed))
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .task(id: OpenKey(shown: active && visible, uid: session.user?.uid)) {
            if active, visible, session.user != nil { model.open() }
        }
    }
}

/// 通知入口和下面的列表：私信和系统通知两样都取到了才一起显示，取失败时显示已经取到的和错误
private struct InboxList: View {
    let conversations: [ChatSummary]?
    let notices: NoticeLists
    let error: String?
    let onOpenNotices: (NoticeTab) -> Void
    let onOpenChat: (_ uid: Int, _ name: String?) -> Void

    var body: some View {
        let others = notices.others
        let complete = conversations != nil && others != nil
        let rows = complete || error != nil ? inboxRows(conversations ?? [], others, systemUnread: notices.unread(.system)) : []
        LazyVStack(spacing: 0) {
            Entries(notices: notices, onOpen: onOpenNotices)
            ForEach(rows) { row in
                switch row {
                case .chat(let summary):
                    let peer = summary.conversation.peer
                    ConversationRow(
                        avatarUid: peer.uid,
                        name: nameOrUid(peer.name, peer.uid),
                        preview: summary.conversation.preview,
                        time: summary.conversation.time,
                        unread: summary.unread
                    ) {
                        if let uid = peer.uid { onOpenChat(uid, peer.name) }
                    }
                case .system(let latest, let unread):
                    ConversationRow(
                        avatarUid: NodeSeek.systemUid,
                        name: "系统通知",
                        preview: latest?.text ?? "暂无其他通知",
                        time: latest?.time,
                        unread: unread
                    ) {
                        onOpenNotices(.system)
                    }
                }
            }
            if let error {
                ListNote(error).frame(maxWidth: .infinity).padding(24)
            } else if !complete {
                Skeleton {
                    VStack(spacing: 0) {
                        ForEach(0..<conversationBones, id: \.self) { _ in ConversationBone() }
                    }
                }
            }
        }
    }

    /// 私信和系统通知那一行，按时间从新到旧。系统通知还没取到时没有那一行
    private func inboxRows(_ conversations: [ChatSummary], _ others: [SystemNotice]?, systemUnread: Int) -> [InboxRow] {
        let system = others.map { [InboxRow.system(latest: $0.first, unread: systemUnread)] } ?? []
        return (conversations.map(InboxRow.chat) + system).sorted { ($0.time ?? .distantPast) > ($1.time ?? .distantPast) }
    }
}

/// 三个通知入口：赞和鸡腿、关注的人、评论和@
private struct Entries: View {
    let notices: NoticeLists
    let onOpen: (NoticeTab) -> Void

    var body: some View {
        HStack(spacing: 0) {
            Entry(label: "赞和鸡腿", icon: "entryReactions", accent: Theme.coralAccent, unread: notices.unread(.reactions)) { onOpen(.reactions) }
            Entry(label: "关注的人", icon: "entryFollowing", accent: Theme.blueAccent, unread: notices.unread(.following)) { onOpen(.following) }
            Entry(label: "评论和@", icon: "entryComments", accent: Theme.mintAccent, unread: notices.unread(.comments)) { onOpen(.comments) }
        }
        .padding(.vertical, 20)
    }
}

/// 一个通知入口：彩色图标放在同色的淡底上，没看过的条数标在右上角；三个平分一行
private struct Entry: View {
    let label: String
    let icon: String
    let accent: ThemeColor
    let unread: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(decorative: icon, bundle: .module)
                    .resizable()
                    .scaledToFit()
                    .frame(width: entryIcon, height: entryIcon)
                    .foregroundStyle(accent)
                    .frame(width: entrySize, height: entrySize)
                    .background(Theme.accentTile(accent), in: RoundedRectangle(cornerRadius: entryRadius))
                    .unreadBadge(unread)
                Text(label).textStyle(.bodyMedium).foregroundStyle(Theme.onSurface)
            }
        }
        .buttonStyle(.fade)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(unread > 0 ? "\(label)，\(unread) 条未读" : label)
    }
}

/// 一个对话：头像、名字、最后一句、时间。unread 是没看的条数，有没看的但数不出几条时为 nil，显示红点
private struct ConversationRow: View {
    let avatarUid: Int?
    let name: String
    let preview: String
    let time: Date?
    let unread: Int?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ConversationLayout {
                Avatar(uid: avatarUid, size: rowAvatar)
            } top: {
                Text(name)
                    .textStyle(.titleSmall)
                    .foregroundStyle(Theme.onSurface)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MetaText(relativeTime(time))
            } bottom: {
                Text(preview.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).joined(separator: " "))
                    .textStyle(.bodyMedium)
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let unread {
                    if unread > 0 { UnreadBadge(count: unread) }
                } else {
                    UnreadDot().padding(.leading, 8)
                }
            }
        }
        .buttonStyle(.highlight)
    }
}

/// 对话的占位，和 `ConversationRow` 用同一个排版
private struct ConversationBone: View {
    var body: some View {
        ConversationLayout {
            AvatarBone(size: rowAvatar)
        } top: {
            TextBone(.titleSmall).frame(width: 72)
            Spacer(minLength: 0)
            TextBone(.bodySmall).frame(width: 36)
        } bottom: {
            TextBone(.bodyMedium).widthFraction(previewBone)
        }
    }
}

/// 对话的排版：左边头像，右边上一行名字和时间，下一行最后一句
private struct ConversationLayout<Leading: View, Top: View, Bottom: View>: View {
    @ViewBuilder let avatar: Leading
    @ViewBuilder let top: Top
    @ViewBuilder let bottom: Bottom

    var body: some View {
        HStack(spacing: 12) {
            avatar
            VStack(spacing: 4) {
                HStack(spacing: 0) { top }
                HStack(spacing: 0) { bottom }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// 没看过的小红点，跟在一行字后面，不写条数
struct UnreadDot: View {
    var body: some View {
        Circle().fill(Theme.unreadMark).frame(width: unreadDot, height: unreadDot).accessibilityLabel("有未读")
    }
}

/// 没登录时占满页面的提示，登录已失效时写失效和重新登录
private struct LoggedOut: View {
    let expired: Bool
    let onLogin: () -> Void

    var body: some View {
        if expired {
            StatusView(icon: Image(icon: .email), title: "登录已失效", detail: "重新登录后查看消息", action: StatusAction("重新登录", action: onLogin))
        } else {
            StatusView(icon: Image(icon: .email), title: "登录后查看消息", action: StatusAction("登录 NodeSeek", action: onLogin))
        }
    }
}
