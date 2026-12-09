@_spi(SiteAccess) import SeekXCore
import Foundation
import Observation
import os

/// 每个账号记着的：在 app 里见过的、提醒过的消息
private let seenKey = "alerts.seen"
private let sentKey = "alerts.sent"

/// 记着的消息的写法：评论 c 加评论编号，系统通知 s 加编号，私信 m 加对方 uid、点、消息编号
private let commentMark = "c"
private let systemMark = "s"
private let chatMark = "m"

/// 系统通知按这几种分开发，和消息页一样；tab 是消息页里对应的通知列表，私信没有
public enum InboxKind: String, CaseIterable, Hashable, Sendable {
    case comments, chats, reactions, following, system

    public var tab: NoticeTab? {
        switch self {
        case .comments: .comments
        case .chats: nil
        case .reactions: .reactions
        case .following: .following
        case .system: .system
        }
    }
}

/// 要提醒的一条：通知列表里的一条，或者对方发来的一条私信
public enum AlertItem: Sendable {
    case notice(Notice)
    case message(peer: SiteUser, ChatMessage)

    public var time: Date? {
        switch self {
        case .notice(.comment(let notice)): notice.time
        case .notice(.system(let notice)): notice.time
        case .message(_, let message): message.time
        }
    }

    /// 记在本机时的写法
    fileprivate var key: String {
        switch self {
        case .notice(.comment(let notice)): commentMark + String(notice.commentId)
        case .notice(.system(let notice)): systemMark + String(notice.id)
        case .message(let peer, let message): chatPrefix(peer.uid) + String(message.id)
        }
    }
}

/// 一种消息要提醒的：items 是还没看、也没在 app 里见过的，从新到旧，空的时候这一种的通知该收掉；fresh 是其中还没提醒过的条数，为 0 时不用再响
public struct InboxAlert: Sendable {
    public let kind: InboxKind
    public let items: [AlertItem]
    public let fresh: Int
}

/// 系统通知要提醒什么，只管当前账号：app 不在前台时由后台定时调 `check`，向站点查一次未读数，等变了的列表重取完，挑出没看过的消息；
/// app 在前台时没看过的都记成见过（app 里有角标，不再提醒，`watchSeen`）。按账号记着见过的和提醒过的，只留现在还没看的
public final class InboxAlerts {
    /// app 在前台：前台时不查也不发，app 由场景的状态告诉这里
    public var foreground = false

    private let unread: Unread
    private let notices: Notices
    private let chats: Chats
    private let sessionStore: SessionStore
    private let defaults = UserDefaults.standard

    init(unread: Unread, notices: Notices, chats: Chats, sessionStore: SessionStore) {
        self.unread = unread
        self.notices = notices
        self.chats = chats
        self.sessionStore = sessionStore
    }

    /// 哪几种消息现在都看过了：列表取到了、里面没有没看的，这几种的通知可以收掉；跟着通知列表和私信列表变
    public var allRead: Set<InboxKind> {
        let lists = notices.lists
        let conversations = chats.conversations
        return Set(InboxKind.allCases.filter { kind in
            if let tab = kind.tab { return lists.notices(tab)?.allSatisfy(\.viewed) == true }
            return conversations?.allSatisfy { $0.unread == 0 } == true
        })
    }

    /// 查一次新消息：app 在前台、没登录或者查不到时返回 nil；查到时返回列表取到了的每种消息要提醒的，并记下这些提醒过了
    public func check() async -> [InboxAlert]? {
        guard !foreground, let uid = sessionStore.user?.uid else { return nil }
        let owner = sessionStore.identity
        guard await SiteWork.run(.poll("后台查看"), { await unread.sync() }) else { return nil }
        guard !foreground, sessionStore.identity == owner else { return nil }
        let now = unseen()
        let seen = stored(seenKey, uid)
        let sent = stored(sentKey, uid)
        let alerts = now.items.map { kind, items in
            let shown = items.filter { !seen.contains($0.key) }
            return InboxAlert(kind: kind, items: shown, fresh: shown.filter { !sent.contains($0.key) }.count)
        }
        let alerted = alerts.flatMap { $0.items.map(\.key) }
        store(seenKey, uid, seen.filter(now.keeps))
        store(sentKey, uid, sent.union(alerted).filter(now.keeps))
        return alerts
    }

    /// app 在前台期间运行：现在没看过的都记成见过，之后通知列表、私信列表每变一次再记一次；所在的任务取消时停下
    public func watchSeen() async {
        while !Task.isCancelled {
            markSeen()
            await nextChange { [notices, chats] in
                _ = notices.lists
                _ = chats.conversations
            }
        }
    }

    /// app 在前台：现在没看过的都记成见过
    private func markSeen() {
        guard let uid = sessionStore.user?.uid else { return }
        let now = unseen()
        let seen = stored(seenKey, uid).filter(now.keeps).union(now.items.flatMap { $0.1.map(\.key) })
        store(seenKey, uid, seen)
        store(sentKey, uid, stored(sentKey, uid).filter(now.keeps))
    }

    /// 现在没看过的消息：只有列表取到了的那几种；不知道的部分是列表没取到、未读数又不是 0 的，或者私信里内容没取到的对话
    private func unseen() -> Unseen {
        let counts = unread.counts
        let lists = notices.lists
        var items: [(InboxKind, [AlertItem])] = []
        var unknown: [String] = []
        for kind in InboxKind.allCases {
            guard let tab = kind.tab, let list = lists.notices(tab) else { continue }
            items.append((kind, list.filter { !$0.viewed }.map(AlertItem.notice)))
        }
        if lists.comments == nil, counts.reply + counts.atMe > 0 { unknown.append(commentMark) }
        if lists.system == nil, counts.message > 0 { unknown.append(systemMark) }
        if let unreadChats = chats.unreadChats() {
            let messages = unreadChats.flatMap { chat in (chat.messages ?? []).map { AlertItem.message(peer: chat.peer, $0) } }
            items.append((.chats, messages.sorted { ($0.time ?? .distantPast) > ($1.time ?? .distantPast) }))
            unknown += unreadChats.filter { $0.messages == nil }.map { chatPrefix($0.peer.uid) }
        } else if counts.message > 0 {
            unknown.append(chatMark)
        }
        return Unseen(items: items, unknown: unknown)
    }

    private func stored(_ name: String, _ uid: Int) -> Set<String> {
        Set(defaults.stringArray(forKey: AccountDefaults.key(name, uid)) ?? [])
    }

    private func store(_ name: String, _ uid: Int, _ keys: Set<String>) {
        defaults.set(keys.sorted(), forKey: AccountDefaults.key(name, uid))
    }
}

/// 现在没看过的消息，按种类；unknown 是不知道有哪些没看的那几部分的写法开头
private struct Unseen {
    let items: [(InboxKind, [AlertItem])]
    let unknown: [String]

    /// 记着的这一条还要留着：它还没看，或者它所在的那部分现在不知道
    func keeps(_ key: String) -> Bool {
        current.contains(key) || unknown.contains { key.hasPrefix($0) }
    }

    private var current: Set<String> {
        Set(items.flatMap { $0.1.map(\.key) })
    }
}

/// 一个人的私信在本机记着时的开头
private func chatPrefix(_ uid: Int?) -> String {
    chatMark + (uid.map(String.init) ?? "?") + "."
}

/// 等 read 里读到的可观察数据变一次；所在的任务取消时不再等
private func nextChange(_ read: @escaping () -> Void) async {
    let once = ResumeOnce()
    await withTaskCancellationHandler {
        await withCheckedContinuation { continuation in
            once.hold(continuation)
            withObservationTracking(read) { once.resume() }
        }
    } onCancel: {
        once.resume()
    }
}

/// 一个等待只放行一次：数据变了和任务取消可能都来，先来的那个放行
private final class ResumeOnce: Sendable {
    private let state = OSAllocatedUnfairLock<(continuation: CheckedContinuation<Void, Never>?, resumed: Bool)>(initialState: (nil, false))

    nonisolated func hold(_ continuation: CheckedContinuation<Void, Never>) {
        let resumeNow = state.withLock { state -> Bool in
            if state.resumed { return true }
            state.continuation = continuation
            return false
        }
        if resumeNow { continuation.resume() }
    }

    nonisolated func resume() {
        let continuation = state.withLock { state -> CheckedContinuation<Void, Never>? in
            guard !state.resumed else { return nil }
            state.resumed = true
            defer { state.continuation = nil }
            return state.continuation
        }
        continuation?.resume()
    }
}
