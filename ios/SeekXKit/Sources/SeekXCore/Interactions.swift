import Foundation

/// 楼层的三种表态：点赞免费，鸡腿和反对消耗鸡腿，都只能做一次；rawValue 是接口路径里的名字
public enum Reaction: String, Hashable, Sendable {
    case upvote
    case like
    case dislike
}

/// count 是操作后的数量，coin 是操作后自己的鸡腿数
public struct ReactionResult: Hashable, Sendable {
    public let count: Int?
    public let coin: Int?
}

/// 对楼层表态，提示和确认的话和网页一样
enum Reactions {
    /// 反对前问的话
    static let dislikeQuestion = "是否反对该回答，这将消耗你两个鸡腿"
    private static let freeLikeQuestion = "是否投喂鸡腿，本次投喂免费"
    private static let paidLikeQuestion = "是否投喂鸡腿，这将消耗你一个鸡腿"

    /// 已经对这层表过这个态时网页提示的话，没表过时为 nil
    static func already(_ comment: Comment, _ reaction: Reaction) -> String? {
        switch reaction {
        case .upvote: comment.upvoted ? "已经点过赞了" : nil
        case .like: comment.liked ? "已经进行过加鸡腿操作" : nil
        case .dislike: comment.disliked ? "已经进行过反对操作" : nil
        }
    }

    /// 投喂鸡腿前问的话，看今天还有没有免费的
    static func likeQuestion(_ freeLikes: FreeLikes) -> String { freeLikes.left ? freeLikeQuestion : paidLikeQuestion }

    static func request(_ commentId: Int, _ reaction: Reaction) -> SiteRequest {
        SiteRequest(path: "/api/statistics/\(reaction.rawValue)", body: Requests.json(["commentId": commentId, "action": Requests.add]))
    }

    static func result(_ text: String) throws -> ReactionResult {
        let json = try Responses.accepted(text)
        return ReactionResult(count: json.int("current"), coin: json.int("coin"))
    }
}

public struct CollectResult: Hashable, Sendable {
    public let collected: Bool
    public let count: Int?
}

/// 我的收藏：收藏的帖子，收藏和取消收藏。站点只给登录的账号自己看
enum Collections {
    static func listUrl(_ page: Int) -> SiteAddress { siteApi("/api/statistics/list-collection?page=\(page)") }

    static func posts(_ text: String, page: Int) throws -> ItemsPage<MemberPost, Int> {
        openEndedPage(try Responses.accepted(text).objects("collections").compactMap(Members.post), page: page)
    }

    static func request(_ postId: Int, collected: Bool) -> SiteRequest {
        SiteRequest(
            path: "/api/statistics/collection",
            body: Requests.json(["postId": postId, "action": collected ? Requests.add : Requests.remove])
        )
    }

    static func result(_ text: String) throws -> CollectResult {
        let json = try Responses.accepted(text)
        return CollectResult(collected: json.string("message") == "added", count: json.int("postCollectionCount"))
    }
}

/// floor 是发布后所在的楼层
public struct SubmitResult: Hashable, Sendable {
    public let floor: Int?
}

/// 站点的内容接口：发评论、编辑评论和主楼、发新帖，请求和网页编辑器发出的一致
enum ContentApi {
    private static let newComment = "new-comment"
    private static let editComment = "edit-comment"
    private static let editDiscussion = "edit-discussion"
    private static let newDiscussion = "new-discussion"
    /// 网页编辑器每次发请求带一个随机的 16 位令牌
    private static let csrfHeader = "csrf-token"
    private static let csrfLength = 16
    private static let csrfCharacters = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
    private static let redirectFloor = UTF16Regex("#(\\d+)$")

    static func newRequest(postId: Int, content: String) -> SiteRequest {
        request(newComment, ["content": content, "mode": newComment, "postId": postId])
    }

    static func editRequest(commentId: Int, content: String) -> SiteRequest {
        request(editComment, ["content": content, "mode": editComment, "commentId": commentId])
    }

    static func editPostRequest(postId: Int, title: String, readLimit: ReadLimit?, content: String) -> SiteRequest {
        request(editDiscussion, ["content": content, "mode": editDiscussion, "title": title, "postId": postId, "rank": ReadLimit.rankOf(readLimit)])
    }

    /// 新帖：标题、板块（分区的代号）、阅读限制和正文，字段的先后照网页
    static func newPostRequest(title: String, category: String, readLimit: ReadLimit?, content: String) -> SiteRequest {
        request(newDiscussion, ["content": content, "mode": newDiscussion, "title": title, "category": category, "rank": ReadLimit.rankOf(readLimit)])
    }

    static func submitted(_ text: String) throws -> SubmitResult {
        let redirect = try Responses.accepted(text).string("redirectHash")
        return SubmitResult(floor: redirect.flatMap { redirectFloor.firstMatch(in: $0)?.group(1) }.flatMap { Int($0) })
    }

    /// 发新帖成功后新帖的 id：网页跳到站点回的 redirect（新帖的地址），从里面取；认不出时为 nil
    static func published(_ text: String) throws -> Int? {
        try Responses.accepted(text).string("redirect").flatMap(Posts.link)?.postId
    }

    private static func request(_ mode: String, _ fields: KeyValuePairs<String, Any?>) -> SiteRequest {
        let token = String((0..<csrfLength).map { _ in csrfCharacters.randomElement()! })
        return SiteRequest(path: "/api/content/\(mode)", body: JSONWriter.object(fields), headers: [csrfHeader: token])
    }
}

/// 帖子里的交易风险提醒，照站点自己的脚本：交易和拼车帖按楼主的 uid 查一次等级，不超过 1 级时提醒
enum PostRisk {
    private static let checkedCategories: Set<String> = ["trade", "carpool"]
    private static let riskyOpLevel = 1
    private static let alertText = "『温馨提醒』检测到楼主用户等级在lv1以下，交易需要通过中介，禁止发起拼车"

    static func checks(_ category: String?) -> Bool { category.map(checkedCategories.contains) ?? false }

    static func alert(_ category: String?, opLevel: Int) -> String? {
        checks(category) && opLevel <= riskyOpLevel ? alertText : nil
    }
}

/// 等级进度：现在是 level 级、有 coin 个鸡腿；经验条从 start 级到 next 级，要从 from 个鸡腿攒到 to 个
public struct LevelProgress: Hashable, Sendable {
    public let level: Int
    public let start: Int
    public let next: Int
    public let from: Int
    public let to: Int
    public let coin: Int

    /// 进度条走了多少，从 0 到 1
    public var fraction: Double { min(max(Double(coin - from) / Double(to - from), 0), 1) }

    /// 升到 next 级还差多少鸡腿。已经是 next 级或更高、或者鸡腿已经够了时为 nil
    public var toNext: Int? { to - coin > 0 && level < next ? to - coin : nil }
}

/// 等级进度的规则，和网页的进度页一致：等级最多按 5 算，一级从 级数²×100 个鸡腿开始，到下一级的 (级数+1)²×100 为止
enum Levels {
    private static let cap = 5
    private static let step = 100

    static func progress(level: Int, coin: Int) -> LevelProgress {
        let start = min(level, cap)
        return LevelProgress(level: level, start: start, next: start + 1, from: threshold(start), to: threshold(start + 1), coin: coin)
    }

    private static func threshold(_ level: Int) -> Int { level * level * step }
}
