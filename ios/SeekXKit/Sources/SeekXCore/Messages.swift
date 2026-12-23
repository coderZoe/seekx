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

/// 系统通知。类型由站点写入的固定文字决定，认不出的都是 `Kind.other`，不会丢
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
