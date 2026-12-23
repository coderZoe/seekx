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
