@_spi(SiteAccess) import SeekXCore
import Foundation

/// 私信列表里的一个对话。unread 是对方发来、还没看的条数：都看过时为 0，有没看的但对话内容没取到、数不出来时为 nil
public struct ChatSummary: Hashable, Sendable {
    public let conversation: Conversation
    public let unread: Int?

    fileprivate func read() -> ChatSummary {
        var conversation = conversation
        conversation.unread = false
        return ChatSummary(conversation: conversation, unread: 0)
    }
}

/// 一个有没看过的私信的对话：对方，和对方发来没看的那几条，对话内容没取到时为 nil
struct UnreadChat {
    let peer: SiteUser
    let messages: [ChatMessage]?
}

/// 我发出去、还没在取回的对话里出现的一条私信；key 在这次运行中不重复
public struct OutgoingMessage: Hashable, Sendable {
    public let key: Int
    public let message: ChatMessage
    fileprivate let markdown: Bool
    public fileprivate(set) var state: OutgoingState
}

/// 发出去的私信现在怎样
public enum OutgoingState: Hashable, Sendable {
    /// 正在发
    case sending
    /// 站点收下了，还没重取到有它的对话；order 是收下的先后
    case sent(order: Int)
    /// 没发出去，reason 是给用户看的原因
    case failed(reason: String)
}

/// 私信：对话列表、和某人的私信、已读、发私信；未读数里私信那一项变了时重取对话列表，有没看过的消息的对话跟着一起取好，数完再一起更新。
/// 都只放在内存里，换了账号或退出时清空
public final class Chats: ObservableObject {
    /// 和每个人的对话，不含系统通知，还没取到时为 nil
    @Published public private(set) var conversations: [ChatSummary]?

    /// 对话列表里系统通知那一行，还没取过列表时为 nil。通知那边拿它判断系统通知有没有变
    private(set) var systemConversation: Conversation?

    /// 对方 uid 到我发给他、还没在取回的对话里出现的私信，按发出的先后
    @Published private var outgoing: [Int: [OutgoingMessage]] = [:]

    /// 这次运行中看过或提前取过的对话，最多留 `chatsKept` 个，每个最近 `chatMessagesKept` 条
    @Published private var kept: [Int: Chat] = [:]

    private let site: SiteClient
    private let sessionStore: SessionStore
    private let unread: Unread
    private let refreshing = AsyncLock()

    /// 留着的对话按最近用到的先后，最近的在后
    private var keptOrder: [Int] = []
    private var outgoingKeys = 0

    /// 站点收下私信的次数，重取对话时拿它分出哪些收下的已经在取回的对话里
    private var acceptances = 0

    /// 对方 uid 到站点收下已读的最后一条消息：取回的列表还没跟上时照样算已读，之后对方发来的新消息仍是未读
    private var marked: [Int: Int] = [:]

    init(site: SiteClient, sessionStore: SessionStore, unread: Unread) {
        self.site = site
        self.sessionStore = sessionStore
        self.unread = unread
        sessionStore.followIdentity { [weak self] _ in self?.reset() }
        unread.followMessages { [weak self] in await self?.prefetch() }
    }

    /// 重新取对话列表，有没看过的消息的对话一起取好；没登录或登录已失效时什么也不做
    public func refresh() async throws {
        await refreshing.lock()
        defer { refreshing.unlock() }
        guard let me = sessionStore.user?.uid else { return }
        let owner = sessionStore.identity
        let rows = try await site.read(NodeSeek.conversationListUrl) { try NodeSeek.parseConversations($0, myUid: me) }
        guard owner == sessionStore.identity else { return }
        systemConversation = rows.first { $0.peer.uid == NodeSeek.systemUid }
        let people = withRead(rows.filter { $0.peer.uid != NodeSeek.systemUid })
        var counts: [Int?] = Array(repeating: 0, count: people.count)
        await withTaskGroup(of: (Int, Int?).self) { group in
            for (index, conversation) in people.enumerated() where conversation.unread {
                group.addTask { [self] in (index, await unreadIn(conversation)) }
            }
            for await (index, count) in group { counts[index] = count }
        }
        guard owner == sessionStore.identity else { return }
        conversations = zip(people, counts).map { ChatSummary(conversation: $0, unread: $1) }
    }

    /// 对话列表还没取过时取一次
    public func ensureLoaded() async throws {
        if conversations == nil { try await refresh() }
    }

    /// 有没看过的私信的对话，按对话列表的顺序：对方和没看的那几条，对话内容没取到时 messages 为 nil；对话列表还没取过时为 nil
    func unreadChats() -> [UnreadChat]? {
        conversations?.filter { $0.unread != 0 }.map { summary in
            let peer = summary.conversation.peer
            let chat = peer.uid.flatMap { uid in summary.unread == nil ? nil : kept[uid].map { (uid, $0) } }
            return UnreadChat(peer: peer, messages: chat.map { unreadMessages(in: $1, from: $0) })
        }
    }

    /// 和某人的私信，同时留在内存里（`chat`）。没登录时抛出 `loginRequired`
    @discardableResult
    public func load(_ uid: Int) async throws -> Chat {
        _ = try sessionStore.requireUser("登录后才能看私信")
        let owner = sessionStore.identity
        let accepted = acceptances
        let chat: Chat
        do {
            chat = try await site.read(NodeSeek.chatUrl(uid)) { try NodeSeek.parseChat($0) }
        } catch {
            if !(error is CancellationError) { Diagnostics.failed("取私信", error) }
            throw error
        }
        if owner == sessionStore.identity {
            var recent = chat
            recent.messages = Array(chat.messages.suffix(chatMessagesKept))
            keep(uid, recent)
            editOutgoing(uid) { list in
                list.filter { message in
                    if case .sent(let order) = message.state { order > accepted } else { true }
                }
            }
        }
        return chat
    }

    /// 内存里和某人的私信，取到新内容时跟着变；这次运行中没看过时为 nil
    public func chat(_ uid: Int) -> Chat? {
        kept[uid]
    }

    /// 和某人的对话页显示着、对话内容变了时调：对方发来没看的告诉站点看过了，站点收下了再在对话列表里标成已读
    public func markViewed(_ uid: Int) {
        guard let chat = kept[uid] else { return }
        let fresh = unreadMessages(in: chat, from: uid).map(\.id)
        guard let upTo = fresh.max() else { return }
        unread.reportViewed([NodeSeek.markMessagesViewed(fresh)]) { [self] in
            let before = marked[uid] ?? 0
            marked[uid] = max(before, upTo)
            conversations = conversations?.map { $0.conversation.peer.uid == uid && $0.conversation.lastId <= upTo ? $0.read() : $0 }
            return UnreadCounts(message: fresh.filter { $0 > before }.count)
        }
    }

    /// 和某人对话里我发出去、还没在取回的对话里出现的私信，按发出的先后
    public func outgoing(_ uid: Int) -> [OutgoingMessage] {
        outgoing[uid] ?? []
    }

    /// 发私信：先记进这个对话（发送中），在后台发完，离开页面也不停；站点收下后重取这个对话和对话列表，
    /// 没收下时留在对话里写着原因，可以 `resend` 或 `discard`。没登录时抛出 `loginRequired`
    public func send(_ uid: Int, text: String, markdown: Bool) throws {
        let me = try sessionStore.requireUser("登录后才能发私信").uid
        outgoingKeys += 1
        let key = outgoingKeys
        let blocks = NodeSeek.messageBlocks(text, markdown: markdown)
        let message = ChatMessage(id: -key, senderUid: me, viewed: true, time: .now, text: text, blocks: blocks)
        let pending = OutgoingMessage(key: key, message: message, markdown: markdown, state: .sending)
        editOutgoing(uid) { $0 + [pending] }
        deliver(pending, to: uid, owner: sessionStore.identity)
    }

    /// 重发没发出去的那条
    public func resend(_ uid: Int, key: Int) {
        guard let message = outgoing[uid]?.first(where: { $0.key == key }), case .failed = message.state else { return }
        let owner = sessionStore.identity
        change(owner, uid, key, to: .sending)
        deliver(message, to: uid, owner: owner)
    }

    /// 不要没发出去的那条了
    public func discard(_ uid: Int, key: Int) {
        editOutgoing(uid) { list in list.filter { $0.key != key } }
    }

    /// 在后台发一条：没收下时记下原因；收下后重取这个对话，没取到时它照样显示成已发出，再重取对话列表
    private func deliver(_ message: OutgoingMessage, to uid: Int, owner: Identity) {
        Task {
            do {
                let request = NodeSeek.sendMessageRequest(receiverUid: uid, content: message.message.text, markdown: message.markdown)
                try NodeSeek.checkAccepted(await site.post(request))
            } catch {
                change(owner, uid, message.key, to: .failed(reason: error.userMessage))
                return
            }
            acceptances += 1
            change(owner, uid, message.key, to: .sent(order: acceptances))
            do {
                try await load(uid)
            } catch {
                if !(error is CancellationError) { Diagnostics.failed("发私信后重取对话", error) }
            }
            do {
                try await SiteWork.run(.prefetch("私信")) { try await refresh() }
            } catch {
                if !(error is CancellationError) { Diagnostics.failed("发私信后更新对话列表", error) }
            }
        }
    }

    private func change(_ owner: Identity, _ uid: Int, _ key: Int, to state: OutgoingState) {
        guard owner == sessionStore.identity else { return }
        editOutgoing(uid) { list in
            list.map { message in
                guard message.key == key else { return message }
                var changed = message
                changed.state = state
                return changed
            }
        }
    }

    /// 改和 uid 的那一份，改完空了就去掉
    private func editOutgoing(_ uid: Int, _ change: ([OutgoingMessage]) -> [OutgoingMessage]) {
        let next = change(outgoing[uid] ?? [])
        outgoing[uid] = next.isEmpty ? nil : next
    }

    /// 未读数里私信那一项变了：重新取对话列表，有没看过的消息的对话跟着取好
    private func prefetch() async {
        do {
            try await SiteWork.run(.prefetch("私信")) { try await refresh() }
        } catch {
            if !(error is CancellationError) { Diagnostics.failed("预取私信", error) }
        }
    }

    /// 对方发来、还没看的条数，从对话内容里数：内存里的对话已经取到最后一条时直接数，否则先取；取不到时为 nil（`load` 记了日志）
    private func unreadIn(_ conversation: Conversation) async -> Int? {
        guard let uid = conversation.peer.uid else { return nil }
        if let chat = kept[uid], (chat.messages.last?.id ?? 0) >= conversation.lastId {
            touch(uid)
            return unreadMessages(in: chat, from: uid).count
        }
        guard let chat = try? await load(uid) else { return nil }
        return unreadMessages(in: chat, from: uid).count
    }

    /// 对方发来、站点说没看过、这里也还没标过的消息
    private func unreadMessages(in chat: Chat, from uid: Int) -> [ChatMessage] {
        let markedUpTo = marked[uid] ?? 0
        return chat.messages.filter { $0.senderUid == uid && !$0.viewed && $0.id > markedUpTo }
    }

    /// 标过已读的对话照样算已读；站点也显示已读的不再记着
    private func withRead(_ rows: [Conversation]) -> [Conversation] {
        let unreadPeers = Set(rows.filter(\.unread).compactMap(\.peer.uid))
        marked = marked.filter { unreadPeers.contains($0.key) }
        return rows.map { row in
            guard row.unread, let uid = row.peer.uid, let markedUpTo = marked[uid], row.lastId <= markedUpTo else { return row }
            var read = row
            read.unread = false
            return read
        }
    }

    /// 留着和 uid 的对话，算作最近用到的；超过 `chatsKept` 个时去掉最久没用的
    private func keep(_ uid: Int, _ chat: Chat) {
        kept[uid] = chat
        touch(uid)
        while keptOrder.count > chatsKept {
            kept[keptOrder.removeFirst()] = nil
        }
    }

    /// 留着的和 uid 的对话算作最近用到的
    private func touch(_ uid: Int) {
        keptOrder.removeAll { $0 == uid }
        keptOrder.append(uid)
    }

    private func reset() {
        conversations = nil
        systemConversation = nil
        outgoing = [:]
        kept = [:]
        keptOrder = []
        marked = [:]
    }
}
