import Foundation

/// 站点给的未读数，message 包含私信和系统通知
public struct UnreadCounts: Hashable, Sendable {
    public var message = 0
    public var atMe = 0
    public var reply = 0

    public init(message: Int = 0, atMe: Int = 0, reply: Int = 0) {
        self.message = message
        self.atMe = atMe
        self.reply = reply
    }

    public var all: Int { message + atMe + reply }

    /// 去掉已经看过的 seen，每一项最少是 0
    public func without(_ seen: UnreadCounts) -> UnreadCounts {
        UnreadCounts(message: max(message - seen.message, 0), atMe: max(atMe - seen.atMe, 0), reply: max(reply - seen.reply, 0))
    }
}

/// 一层楼的位置，页号由楼层算出
public struct FloorRef: Hashable, Sendable {
    public let postId: Int
    public let floor: Int

    public init(postId: Int, floor: Int) {
        self.postId = postId
        self.floor = floor
    }
}

/// 一条私信对话，preview 是最后一条消息的原文，unread 表示对方发来的消息还没看
public struct Conversation: Hashable, Sendable {
    public let peer: SiteUser
    public let lastId: Int
    public let preview: String
    public let time: Date?
    public var unread: Bool
}

/// 通知列表里的一条：系统通知或者评论通知。一个通知列表里只有一种
public enum Notice: Hashable, Sendable {
    case system(SystemNotice)
    case comment(CommentNotice)

    /// 在同一个通知列表里不重复
    public var key: Int {
        switch self {
        case .system(let notice): notice.id
        case .comment(let notice): notice.commentId
        }
    }

    public var viewed: Bool {
        switch self {
        case .system(let notice): notice.viewed
        case .comment(let notice): notice.viewed
        }
    }

    public var time: Date? {
        switch self {
        case .system(let notice): notice.time
        case .comment(let notice): notice.time
        }
    }
}

/// 系统通知。类型由站点写入的固定文字决定，认不出的都是 [Kind.other]，不会丢
public struct SystemNotice: Hashable, Sendable {
    public let id: Int
    public var viewed: Bool
    public let time: Date?
    public let kind: Kind

    public enum Kind: Hashable, Sendable {
        /// reaction 是 upvote（星辰点赞）或 like（投喂鸡腿）
        case commentReacted(user: SiteUser, reaction: Reaction, floor: FloorRef)
        case postReacted(user: SiteUser, reaction: Reaction, postId: Int, title: String)
        /// 关注的人发了新帖，通知里显示的是新帖主楼的标题
        case newPost(user: SiteUser, postId: Int)
        case other(blocks: [Block])
    }

    /// 认不出的系统通知的纯文字
    public var text: String? {
        if case .other(let blocks) = kind { return blocks.plainText() }
        return nil
    }
}

/// "回复主题"和"@我"里的一条评论。两个列表各有自己的通知 id，只在一个列表里时另一个为 nil
public struct CommentNotice: Hashable, Sendable {
    public let commentId: Int
    public var replyId: Int?
    public var mentionId: Int?
    public var viewed: Bool
    public let floor: FloorRef
    public let title: String
    public let user: SiteUser
    public let time: Date?
}

/// 一条评论和我的关系，由评论里站点写入的回复和引用标记决定
public enum CommentRelation: Hashable, Sendable {
    /// floor 是被回复的楼层，0 是我的帖子
    case reply(floor: Int)
    case quote(floor: Int)
    /// 在我的帖子下评论，没有标记我
    case postComment
    /// 正文里提到了我，但不是回复或引用
    case mention
}

/// 楼层回复或引用的目标，kind 是回复还是引用
public struct SnippetTarget: Hashable, Sendable {
    public let floor: Int
    public let name: String
    public let kind: ReplyKind

    public init(floor: Int, name: String, kind: ReplyKind) {
        self.floor = floor
        self.name = name
        self.kind = kind
    }
}

/// 通知里显示的楼层内容：帖子标题、这层自己写的话（只有文字和表情）、回复或引用的目标
public struct FloorSnippet: Hashable, Sendable {
    public let title: String
    public let inlines: [Inline]
    public var targets: [SnippetTarget] = []

    public init(title: String, inlines: [Inline], targets: [SnippetTarget] = []) {
        self.title = title
        self.inlines = inlines
        self.targets = targets
    }
}

/// 私信的对方，level 是等级
public struct ChatPeer: Hashable, Sendable {
    /// 对方不超过这一级时，网页提醒交易风险
    private static let riskyLevel = 1

    public let user: SiteUser
    public let level: Int

    /// 对方等级低时网页上的交易风险提醒，一行一句，第一句是标题：照站点通知页的脚本，不用提醒时为 nil
    public var riskAlert: [String]? {
        guard level <= Self.riskyLevel else { return nil }
        return [
            "『温馨提醒』检测到对方用户等级只有Lv\(level)，账户风险较高",
            "与对方交易需要通过中介（详见交易版块置顶），禁止对方发起拼车",
            "切记不要通过虚拟币支付，不要通过telegram交易",
            "如果对方不愿意走中介，大概率是诈骗用户，及时发帖曝光并 @admin",
        ]
    }
}

/// text 是原文，blocks 是显示的内容
public struct ChatMessage: Hashable, Sendable {
    public let id: Int
    public let senderUid: Int
    public let viewed: Bool
    public let time: Date?
    public let text: String
    public let blocks: [Block]

    public init(id: Int, senderUid: Int, viewed: Bool, time: Date?, text: String, blocks: [Block]) {
        self.id = id
        self.senderUid = senderUid
        self.viewed = viewed
        self.time = time
        self.text = text
        self.blocks = blocks
    }
}

/// 和某人的私信，从旧到新；站点没给全对方的信息时 peer 为 nil
public struct Chat: Hashable, Sendable {
    public let peer: ChatPeer?
    public var messages: [ChatMessage]
}

/// 消息：未读数、评论和 @ 的通知、私信（系统通知也是私信）的地址、请求和解析。站点拒绝时抛出 [SiteRefusal]
enum Inbox {
    /// 系统通知是这个账号发来的私信
    static let systemUid = 5230

    static let unreadUrl = siteApi("/api/notification/unread-count")
    /// 别人在我的帖子下的评论，网页叫"回复主题"
    static let replyListUrl = siteApi("/api/notification/reply-to-me/list")
    /// 正文标记了我的评论，"回复"和"引用"按钮都算
    static let mentionListUrl = siteApi("/api/notification/at-me/list")
    static let conversationListUrl = siteApi("/api/notification/message/list")

    private static let conversations = "msgArray"
    private static let notices = "data"
    private static let createdAt = "created_at"

    /// 网页上和某人私信的页面 /notification#/message?mode=talk&to=uid，参数的先后不定
    private static let chatPath = UTF16Regex("^/notification/?#/message\\?([^#]*)$")

    /// 和某人的私信内容，uid 为 [systemUid] 时是系统通知
    static func chatUrl(_ uid: Int) -> SiteAddress { siteApi("/api/notification/message/with/\(uid)") }

    /// 网页上和 uid 私信的页面地址
    static func chatPage(_ uid: Int) -> String { "\(NodeSeek.baseUrl)/notification#/message?mode=talk&to=\(uid)" }

    /// 私信页面地址里对方的 uid，别的地址为 nil
    static func chatLink(_ url: String) -> Int? {
        guard let query = SiteLinks.path(url).flatMap({ chatPath.wholeMatch(in: $0)?.group(1) }) else { return nil }
        var params: [String: String] = [:]
        for pair in query.split(separator: "&", omittingEmptySubsequences: false) {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            params[String(parts[0])] = parts.count > 1 ? String(parts[1]) : ""
        }
        return params["mode"] == "talk" ? params["to"].flatMap { Int($0) } : nil
    }

    static func markRepliesViewed(_ ids: [Int]) -> SiteRequest { markViewed("reply-to-me", "replys", ids) }

    static func markMentionsViewed(_ ids: [Int]) -> SiteRequest { markViewed("at-me", "atMe", ids) }

    static func markMessagesViewed(_ ids: [Int]) -> SiteRequest { markViewed("message", "messages", ids) }

    /// 楼主打开自己帖子的一页时网页发的：这些楼层（评论编号）里回复我的通知看过了
    static func markFloorRepliesViewed(_ commentIds: [Int]) -> SiteRequest {
        SiteRequest(path: "/api/notification/reply-to-me/markViewedComments", body: Requests.json(["comments": commentIds]))
    }

    static func sendRequest(receiverUid: Int, content: String, markdown: Bool) -> SiteRequest {
        SiteRequest(
            path: "/api/notification/message/send",
            body: Requests.json(["receiverUid": receiverUid, "content": content, "markdown": markdown])
        )
    }

    /// 评论和我的关系：评论内容里回复或引用了我的哪一层；还没取到评论内容时只能从所在列表判断
    static func relation(_ notice: CommentNotice, _ snippet: FloorSnippet?, myName: String?) -> CommentRelation {
        if let target = target(snippet, myName) {
            return target.kind == .quote ? .quote(floor: target.floor) : .reply(floor: target.floor)
        }
        return notice.mentionId != nil ? .mention : .postComment
    }

    /// 评论回复或引用了我的那一层，通知里要显示我在那一层的原话；指向主楼时只显示帖子标题，为 nil
    static func originalFloor(_ snippet: FloorSnippet?, myName: String?) -> Int? {
        target(snippet, myName).map(\.floor).flatMap { $0 > 0 ? $0 : nil }
    }

    /// 评论内容里第一个回复或引用我的
    private static func target(_ snippet: FloorSnippet?, _ myName: String?) -> SnippetTarget? {
        guard let myName else { return nil }
        return snippet?.targets.first { $0.name == myName }
    }

    static func unread(_ text: String) throws -> UnreadCounts { unreadCounts(try Responses.accepted(text).object("unreadCount")) }

    /// 未读数接口和页面里的 unViewedCount 一样分成这几项，另有一项 all 是它们的和
    static func unreadCounts(_ counts: JSONObject?) -> UnreadCounts {
        UnreadCounts(message: counts?.int("message") ?? 0, atMe: counts?.int("atMe") ?? 0, reply: counts?.int("reply") ?? 0)
    }

    /// 和网页一样按对方去重，自己发出的最后一条算已读
    static func conversations(_ text: String, myUid: Int) throws -> [Conversation] {
        try Responses.accepted(text).objects(conversations).compactMap { conversation($0, myUid) }
            .uniqued(by: { $0.peer.uid })
            .sorted { ($0.time ?? .distantPast) > ($1.time ?? .distantPast) }
    }

    static func commentNotices(replies: String, mentions: String) throws -> [CommentNotice] {
        let fromReplies = try Responses.accepted(replies).objects(notices).compactMap { commentNotice($0, mention: false) }
        let fromMentions = try Responses.accepted(mentions).objects(notices).compactMap { commentNotice($0, mention: true) }
        var merged: [Int: CommentNotice] = [:]
        var order: [Int] = []
        for notice in fromReplies + fromMentions {
            if let existing = merged[notice.commentId] {
                merged[notice.commentId] = combine(existing, notice)
            } else {
                merged[notice.commentId] = notice
                order.append(notice.commentId)
            }
        }
        return order.compactMap { merged[$0] }.sorted { ($0.time ?? .distantPast) > ($1.time ?? .distantPast) }
    }

    static func chat(_ text: String) throws -> Chat {
        let json = try Responses.accepted(text)
        return Chat(peer: json.object("talkTo").flatMap(chatPeer), messages: json.objects(conversations).compactMap(chatMessage).uniqued(by: \.id))
    }

    static func blocks(_ text: String, markdown: Bool) -> [Block] {
        markdown ? Markdown.blocks(text) : Markdown.plainBlocks(text)
    }

    /// 按发送时间从旧到新的原始消息，系统通知也是这个结构
    static func messages(_ text: String) throws -> [JSONObject] { try Responses.accepted(text).objects(conversations) }

    /// 标记通知已读，list 是接口路径里的列表名，field 是内容里的字段名
    private static func markViewed(_ list: String, _ field: String, _ ids: [Int]) -> SiteRequest {
        SiteRequest(path: "/api/notification/\(list)/markViewed", body: JSONWriter.object([field: ids]))
    }

    private static func conversation(_ json: JSONObject, _ myUid: Int) -> Conversation? {
        guard let sender = json.int("sender_id"), let receiver = json.int("receiver_id"), let lastId = json.int("max_id") else { return nil }
        let sentByMe = sender == myUid
        return Conversation(
            peer: SiteUser(uid: sentByMe ? receiver : sender, name: json.string(sentByMe ? "receiver_name" : "sender_name")),
            lastId: lastId,
            preview: json.string("content") ?? "",
            time: json.date(createdAt),
            unread: !sentByMe && !json.flag("viewed")
        )
    }

    private static func commentNotice(_ json: JSONObject, mention: Bool) -> CommentNotice? {
        guard let id = json.int("id"), let commentId = json.int("comment_id"),
              let postId = json.int("post_id"), let floor = json.int("floor_id") else { return nil }
        return CommentNotice(
            commentId: commentId,
            replyId: mention ? nil : id,
            mentionId: mention ? id : nil,
            viewed: json.flag("viewed"),
            floor: FloorRef(postId: postId, floor: floor),
            title: json.string("title") ?? "",
            user: SiteUser(uid: json.int("commenter_id"), name: json.string("commenter_name")),
            time: json.date(createdAt)
        )
    }

    /// 两个列表各记各的已读状态，有一边没看就算没看
    private static func combine(_ first: CommentNotice, _ second: CommentNotice) -> CommentNotice {
        var combined = first
        combined.replyId = first.replyId ?? second.replyId
        combined.mentionId = first.mentionId ?? second.mentionId
        combined.viewed = first.viewed && second.viewed
        return combined
    }

    private static func chatPeer(_ json: JSONObject) -> ChatPeer? {
        guard let uid = json.int("member_id"), let level = json.int("rank") else { return nil }
        return ChatPeer(user: SiteUser(uid: uid, name: json.string("member_name")), level: level)
    }

    private static func chatMessage(_ json: JSONObject) -> ChatMessage? {
        guard let id = json.int("id"), let sender = json.int("sender_id") else { return nil }
        let text = json.string("content") ?? ""
        return ChatMessage(
            id: id,
            senderUid: sender,
            viewed: json.flag("viewed"),
            time: json.date(createdAt),
            text: text,
            blocks: blocks(text, markdown: json.flag("is_markdown"))
        )
    }
}

/// 解析系统通知。这些固定文字由站点生成，认不出的格式归到 [SystemNotice.Kind.other]
enum SystemNotices {
    private static let upvoteText = "星辰点赞"
    private static let likeText = "投喂鸡腿"
    private static let userLink = "\\[([^\\]]*)\\]\\(([^)]*)\\)"
    private static let reaction = "(\(upvoteText)|\(likeText))"

    /// 您的 [评论](…/post-1-2#3) 被用户 [名字](…/space/4) 星辰点赞
    private static let commentReacted = UTF16Regex("^您的 \\[[^\\]]*\\]\\(([^)]*)\\) 被用户 \(userLink) \(reaction)\\s*$")
    /// 您的帖子『[标题](…/post-1-1)』被用户 [名字](…/space/4) 投喂鸡腿
    private static let postReacted = UTF16Regex("(?s)^您的帖子『\\[(.*)\\]\\(([^)]*)\\)』被用户 \(userLink) \(reaction)\\s*$")
    /// 你关注的用户[名字](…/space/4)发布了一篇[新的帖子](…/post-1-1)
    private static let newPost = UTF16Regex("^你关注的用户\(userLink)发布了一篇\\[[^\\]]*\\]\\(([^)]*)\\)\\s*$")

    static func parse(_ text: String) throws -> [SystemNotice] { try Inbox.messages(text).compactMap(notice).uniqued(by: \.id) }

    private static func notice(_ json: JSONObject) -> SystemNotice? {
        guard let id = json.int("id") else { return nil }
        let content = json.string("content") ?? ""
        let kind: SystemNotice.Kind = kind(of: content) ?? .other(blocks: Inbox.blocks(content, markdown: json.flag("is_markdown")))
        return SystemNotice(id: id, viewed: json.flag("viewed"), time: json.date("created_at"), kind: kind)
    }

    private static func kind(of content: String) -> SystemNotice.Kind? {
        if let match = commentReacted.firstMatch(in: content),
           let post = Posts.link(match.group(1) ?? ""), let floor = post.floor,
           let user = user(match.group(2), match.group(3)) {
            return .commentReacted(user: user, reaction: reaction(match.group(4)), floor: FloorRef(postId: post.postId, floor: floor))
        }
        if let match = postReacted.firstMatch(in: content),
           let post = Posts.link(match.group(2) ?? ""),
           let user = user(match.group(3), match.group(4)) {
            return .postReacted(user: user, reaction: reaction(match.group(5)), postId: post.postId, title: match.group(1) ?? "")
        }
        if let match = newPost.firstMatch(in: content),
           let post = Posts.link(match.group(3) ?? ""),
           let user = user(match.group(1), match.group(2)) {
            return .newPost(user: user, postId: post.postId)
        }
        return nil
    }

    /// 通知里链到主页的用户，链接不是用户主页时为 nil
    private static func user(_ name: String?, _ url: String?) -> SiteUser? {
        Members.spaceLink(url ?? "").map { SiteUser(uid: $0, name: name ?? "") }
    }

    private static func reaction(_ text: String?) -> Reaction { text == upvoteText ? .upvote : .like }
}
