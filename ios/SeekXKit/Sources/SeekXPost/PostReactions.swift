import Combine
import SeekXCore
import SeekXData
import SeekXUI

/// 等确认的投喂鸡腿或反对：message 是网页的原话
struct PendingReaction {
    let comment: Comment
    let reaction: Reaction
    let message: String
}

/// 发出去、站点还没回话的表态，楼层底部的按钮盯着它
final class SendingReactions: ObservableObject {
    @Published fileprivate(set) var keys: Set<Key> = []

    struct Key: Hashable {
        let commentId: Int
        let reaction: Reaction
    }

    func contains(_ comment: Comment, _ reaction: Reaction) -> Bool {
        keys.contains(Key(commentId: comment.id, reaction: reaction))
    }
}

/// 楼层的表态和帖子的收藏
final class PostReactions: ObservableObject {
    @Published private(set) var pending: PendingReaction?
    /// 收藏或取消收藏发出去了、站点还没回话
    @Published private(set) var collecting = false
    let sending = SendingReactions()

    private let reactions: Reactions
    private let collections: Collections
    private let postId: Int
    private let feed: PostFeed
    private let actions: Work
    private let notify: (Toast) -> Void

    init(reactions: Reactions, collections: Collections, postId: Int, feed: PostFeed, actions: Work, notify: @escaping (Toast) -> Void) {
        self.reactions = reactions
        self.collections = collections
        self.postId = postId
        self.feed = feed
        self.actions = actions
        self.notify = notify
    }

    /// 表态：照数据层说的，已经表过时提示，要扣鸡腿时先问，点赞直接发
    func react(_ comment: Comment, _ reaction: Reaction) {
        actions.launch { [self] in
            switch try await reactions.step(comment, reaction) {
            case .already(let message): notify(.hint(message))
            case .ask(let message): pending = PendingReaction(comment: comment, reaction: reaction, message: message)
            case .go: try await send(comment, reaction)
            }
        }
    }

    func cancel() {
        pending = nil
    }

    /// 确认了问的那次表态
    func confirm(_ confirmed: PendingReaction) {
        pending = nil
        actions.launch { [self] in try await send(confirmed.comment, confirmed.reaction) }
    }

    /// 收藏或取消收藏：站点收下了才改按钮和收藏数，没收下时界面不变
    func toggleCollected() {
        guard !collecting else { return }
        let target = !feed.content.collected
        collecting = true
        actions.launch { [self] in
            defer { collecting = false }
            let result = try await collections.set(postId: postId, collected: target)
            let now = feed.content
            let count = now.collectionCount + (result.collected == now.collected ? 0 : result.collected ? 1 : -1)
            feed.setCollected(result.collected, count: result.count ?? count)
        }
    }

    /// 发出表态，站点收下了才在楼层上标出来、更新数字，没收下时楼层不变
    private func send(_ comment: Comment, _ reaction: Reaction) async throws {
        let key = SendingReactions.Key(commentId: comment.id, reaction: reaction)
        guard !sending.keys.contains(key) else { return }
        sending.keys.insert(key)
        defer { sending.keys.remove(key) }
        let result = try await reactions.react(commentId: comment.id, reaction: reaction)
        feed.updateComment(comment.id) { comment in
            switch reaction {
            case .upvote:
                comment.upvoted = true
                comment.upvoteCount = result.count ?? comment.upvoteCount + 1
            case .like:
                comment.liked = true
                comment.likeCount = result.count ?? comment.likeCount + 1
            case .dislike:
                comment.disliked = true
                comment.dislikeCount = result.count ?? comment.dislikeCount + 1
            }
        }
    }
}
