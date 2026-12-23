@_spi(SiteAccess) import SeekXCore
import Combine
import Foundation

/// 消息页里的通知列表
public enum NoticeTab: Hashable, Sendable, CaseIterable {
    case reactions, following, comments, system
}

/// 通知现在的样子，都按时间从新到旧，nil 表示还没取到
public struct NoticeLists: Sendable {
    fileprivate(set) var system: [SystemNotice]?
    fileprivate(set) var comments: [CommentNotice]?

    /// 系统通知和评论、@ 都取到过
    public var loaded: Bool { system != nil && comments != nil }

    /// 系统通知那一栏：站点别的通知，原样显示
    public var others: [SystemNotice]? { system?.filter(\.isOther) }

    /// 一个通知列表里的通知
    public func notices(_ tab: NoticeTab) -> [Notice]? {
        switch tab {
        case .reactions: system?.filter(\.isReaction).map(Notice.system)
        case .following: system?.filter(\.isNewPost).map(Notice.system)
        case .comments: comments?.map(Notice.comment)
        case .system: others?.map(Notice.system)
        }
    }

    /// 一个通知列表里没看过的条数
    public func unread(_ tab: NoticeTab) -> Int {
        notices(tab)?.filter { !$0.viewed }.count ?? 0
    }
}

private extension SystemNotice {
    var isReaction: Bool {
        switch kind {
        case .commentReacted, .postReacted: true
        case .newPost, .other: false
        }
    }

    var isNewPost: Bool {
        if case .newPost = kind { return true }
        return false
    }

    var isOther: Bool {
        if case .other = kind { return true }
        return false
    }
}

private extension Notice {
    /// 这条通知要显示的楼层，通知本身带全内容时为 nil
    var wantedFloor: WantedFloor? {
        switch self {
        case .comment(let notice): WantedFloor(floor: notice.floor, time: notice.time)
        case .system(let notice):
            switch notice.kind {
            case .commentReacted(_, _, let floor): WantedFloor(floor: floor, time: notice.time)
            case .newPost(_, let postId): WantedFloor(floor: FloorRef(postId: postId, floor: 0), time: notice.time)
            case .postReacted, .other: nil
            }
        }
    }
}

/// 通知：赞和鸡腿、关注的人发的帖子、评论和 @、系统通知，看过的标为已读，以及通知里显示的楼层内容；
/// 回复或 @我的未读数变了时重取评论和 @，私信的未读数变了、私信那边重取完对话列表后，系统通知那一行对不上时重取系统通知
public final class Notices: ObservableObject {
    /// 当前账号的通知，换了账号或退出时回到还没取过
    @Published public private(set) var lists = NoticeLists()

    private let site: SiteClient
    private let sessionStore: SessionStore
    /// 通知里显示的楼层内容，通知页盯着它
    public let floors: FloorSnippets
    private let unread: Unread
    private let systemConversation: () -> Conversation?
    private let refreshingSystem = AsyncLock()
    private let refreshingComments = AsyncLock()

    /// 站点收下了已读的通知：取回的列表还没跟上时照样算已读，站点也显示已读后就不再记
    private var markedSystem: Set<Int> = []
    private var markedComments: Set<Int> = []

    /// 每个通知列表要取楼层内容的条数：滑到哪一批，就取到那一批和下一批
    private var reading: [NoticeTab: Int] = [:]

    /// 楼主在自己帖子里看到、还没告诉站点的楼层（评论编号），站点收下了的，和等着发的那一次
    private var seenFloors: Set<Int> = []
    private var toldFloors: Set<Int> = []
    private var tellingFloors: Task<Void, Never>?

    /// systemConversation 是私信列表里系统通知那一行；私信那边要先登记跟着未读数，它重取完对话列表，这里再看系统通知那一行
    init(site: SiteClient, sessionStore: SessionStore, floors: FloorSnippets, unread: Unread, systemConversation: @escaping () -> Conversation?) {
        self.site = site
        self.sessionStore = sessionStore
        self.floors = floors
        self.unread = unread
        self.systemConversation = systemConversation
        floors.switchTo(sessionStore.identity)
        sessionStore.followIdentity { [weak self] who in self?.switchTo(who) }
        unread.followComments { [weak self] in
            await self?.prefetch("预取评论通知", refresh: { try await $0.refreshComments() }, part: { $0.notices(.comments) })
        }
        unread.followMessages { [weak self] in
            guard let self, let row = self.systemConversation(), systemOutdated(row) else { return }
            await prefetch("预取系统通知", refresh: { try await $0.refreshSystem() }, part: { $0.system?.map(Notice.system) })
        }
    }

    /// 两个列表还没都取过时取一次
    public func ensureLoaded() async throws {
        if !lists.loaded { try await refresh() }
    }

    /// 依次取系统通知和评论、@，每取到一种就更新；没登录时什么也不做
    public func refresh() async throws {
        try await refreshSystem()
        try await refreshComments()
    }

    /// 通知列表打开着、滑到了第 lastVisible 条（从 0 数）：去取这一批和下一批通知里缺的楼层内容
    public func viewing(_ tab: NoticeTab, lastVisible: Int) {
        let upTo = ((lastVisible + noticeFloorLookahead) / noticeFloorBatch + 1) * noticeFloorBatch
        reading[tab] = max(reading[tab] ?? 0, upTo)
        requestFloors(tab)
    }

    /// 这些通知看过了：告诉站点，站点收下了再在列表里标成已读
    public func markViewed(_ notices: [Notice]) {
        var system: [Int] = []
        var comments: [CommentNotice] = []
        for notice in notices {
            switch notice {
            case .system(let notice): system.append(notice.id)
            case .comment(let notice): comments.append(notice)
            }
        }
        if !system.isEmpty { markSystemViewed(system) }
        if !comments.isEmpty { markCommentsViewed(comments) }
    }

    /// 在 op 的帖子里看到了这些楼层：我是楼主时，和网页一样告诉站点这些楼层里回复我的通知看过了，
    /// 攒够 `seenFloorBatch` 层或 `seenFloorSettle` 内没再看到新楼层时一起发；不是楼主、没登录时什么也不做
    public func floorsSeen(op: Int?, floors seen: [Comment]) {
        guard let me = sessionStore.user?.uid, op == me else { return }
        let before = seenFloors.count
        seenFloors.formUnion(seen.filter { $0.author.user.uid != me && !toldFloors.contains($0.id) }.map(\.id))
        guard seenFloors.count > before else { return }
        tellingFloors?.cancel()
        if seenFloors.count >= seenFloorBatch {
            tellingFloors = nil
            tellFloorsSeen()
        } else {
            tellingFloors = Task { [weak self] in
                do { try await Task.sleep(for: seenFloorSettle) } catch { return }
                self?.tellFloorsSeen()
            }
        }
    }

    /// 把攒下的楼层告诉站点；站点收下后，回复的未读数减掉这些楼层上还没看的回复通知，列表里只把回复我的通知标成已读
    private func tellFloorsSeen() {
        let ids = seenFloors.subtracting(toldFloors)
        seenFloors = []
        guard !ids.isEmpty else { return }
        unread.reportViewed([NodeSeek.markFloorRepliesViewed(Array(ids))]) { [self] in
            let newly = ids.subtracting(toldFloors)
            toldFloors.formUnion(newly)
            let replies = (lists.comments ?? []).filter { $0.replyId != nil && !$0.viewed && newly.contains($0.commentId) }
            let onlyReplies = replies.filter { $0.mentionId == nil }
            if !onlyReplies.isEmpty {
                markedComments.formUnion(onlyReplies.map(\.commentId))
                lists.comments = lists.comments.map(withReadComments)
            }
            return UnreadCounts(reply: replies.count)
        }
    }

    /// 换了账号或退出：清掉通知、已读标记和要取的条数，楼层内容换成这个账号存的
    private func switchTo(_ who: Identity) {
        lists = NoticeLists()
        markedSystem = []
        markedComments = []
        reading = [:]
        tellingFloors?.cancel()
        seenFloors = []
        toldFloors = []
        floors.switchTo(who)
    }

    private func refreshSystem() async throws {
        await refreshingSystem.lock()
        defer { refreshingSystem.unlock() }
        guard sessionStore.user != nil else { return }
        let owner = sessionStore.identity
        let system = try await site.read(NodeSeek.chatUrl(NodeSeek.systemUid)) { try NodeSeek.parseSystemNotices($0) }
        guard owner == sessionStore.identity else { return }
        lists.system = withReadSystem(system.reversed())
        for tab in reading.keys { requestFloors(tab) }
    }

    private func refreshComments() async throws {
        await refreshingComments.lock()
        defer { refreshingComments.unlock() }
        guard sessionStore.user != nil else { return }
        let owner = sessionStore.identity
        let comments = try await site.read([NodeSeek.replyListUrl, NodeSeek.mentionListUrl]) {
            try NodeSeek.parseCommentNotices(replies: $0[0], mentions: $0[1])
        }
        guard owner == sessionStore.identity else { return }
        lists.comments = withReadComments(comments)
        for tab in reading.keys { requestFloors(tab) }
    }

    /// 在后台用 refresh 重取一种通知，part 是取到的那种里的通知；没看过的楼层内容也取完才返回，点进来时内容已经在了
    private func prefetch(_ what: String, refresh: (Notices) async throws -> Void, part: (NoticeLists) -> [Notice]?) async {
        do {
            try await SiteWork.run(.prefetch("通知")) { try await refresh(self) }
        } catch {
            if !(error is CancellationError) { Diagnostics.failed(what, error) }
            return
        }
        await floors.fetch((part(lists) ?? []).filter { !$0.viewed }.compactMap(\.wantedFloor))
    }

    /// 私信列表里系统通知那一行和这里的对不上：有了更新的一条，或者最新一条的已读不一样；还没取过系统通知时，那一行有没看过的才算
    private func systemOutdated(_ row: Conversation) -> Bool {
        guard let system = lists.system else { return row.unread }
        guard let newest = system.first else { return row.lastId > 0 }
        return row.lastId > newest.id || row.unread == newest.viewed
    }

    private func markSystemViewed(_ ids: [Int]) {
        let fresh = ids.filter { !markedSystem.contains($0) }
        guard !fresh.isEmpty else { return }
        unread.reportViewed([NodeSeek.markMessagesViewed(fresh)]) { [self] in
            let newly = fresh.filter { !markedSystem.contains($0) }
            markedSystem.formUnion(newly)
            lists.system = lists.system.map(withReadSystem)
            return UnreadCounts(message: newly.count)
        }
    }

    private func markCommentsViewed(_ notices: [CommentNotice]) {
        let fresh = notices.filter { !markedComments.contains($0.commentId) }
        guard !fresh.isEmpty else { return }
        let replies = fresh.compactMap(\.replyId)
        let mentions = fresh.compactMap(\.mentionId)
        var requests: [SiteRequest] = []
        if !replies.isEmpty { requests.append(NodeSeek.markRepliesViewed(replies)) }
        if !mentions.isEmpty { requests.append(NodeSeek.markMentionsViewed(mentions)) }
        unread.reportViewed(requests) { [self] in
            let newly = fresh.filter { !markedComments.contains($0.commentId) }
            markedComments.formUnion(newly.map(\.commentId))
            lists.comments = lists.comments.map(withReadComments)
            return UnreadCounts(atMe: newly.filter { $0.mentionId != nil }.count, reply: newly.filter { $0.replyId != nil }.count)
        }
    }

    private func requestFloors(_ tab: NoticeTab) {
        guard let count = reading[tab], let notices = lists.notices(tab) else { return }
        floors.request(notices.prefix(count).compactMap(\.wantedFloor))
    }

    /// 标过已读的照样算已读；站点也显示已读的不再记着
    private func withReadSystem(_ system: [SystemNotice]) -> [SystemNotice] {
        markedSystem.formIntersection(system.filter { !$0.viewed }.map(\.id))
        return system.map { notice in
            guard markedSystem.contains(notice.id) else { return notice }
            var read = notice
            read.viewed = true
            return read
        }
    }

    private func withReadComments(_ comments: [CommentNotice]) -> [CommentNotice] {
        markedComments.formIntersection(comments.filter { !$0.viewed }.map(\.commentId))
        return comments.map { notice in
            guard markedComments.contains(notice.commentId) else { return notice }
            var read = notice
            read.viewed = true
            return read
        }
    }
}
