@_spi(SiteAccess) import SeekXCore

/// 表态之前先做的：已经表过时提示，要扣鸡腿时先问，点赞直接做；带着的话是网页的原话
public enum ReactionStep: Sendable {
    case already(String)
    case ask(String)
    case go
}

/// 对楼层表态：点赞、投喂鸡腿、反对
public final class Reactions {
    private let site: SiteClient
    private let attendance: Attendance

    init(site: SiteClient, attendance: Attendance) {
        self.site = site
        self.attendance = attendance
    }

    /// 表态，站点拒绝时抛出站点的原话
    public func react(commentId: Int, reaction: Reaction) async throws -> ReactionResult {
        try NodeSeek.parseReaction(try await site.post(NodeSeek.reactionRequest(commentId: commentId, reaction: reaction)))
    }

    /// 对这层表这个态之前先做什么，照网页：投喂鸡腿前先查今天还有没有免费的，查不到时抛出，这次不表态
    public func step(_ comment: Comment, _ reaction: Reaction) async throws -> ReactionStep {
        if let message = NodeSeek.alreadyReacted(comment, reaction) { return .already(message) }
        switch reaction {
        case .upvote: return .go
        case .like: return .ask(NodeSeek.likeQuestion(try await attendance.freeLikes()))
        case .dislike: return .ask(NodeSeek.dislikeQuestion())
        }
    }
}
