import Observation
import SeekXCore
import SeekXData
import SeekXUI

/// 等确认的投喂鸡腿或反对：message 是网页的原话
struct PendingReaction {
    let comment: Comment
    let reaction: Reaction
    let message: String
}

/// 楼层的表态和帖子的收藏
@Observable
final class PostReactions {
    private(set) var pending: PendingReaction?

    @ObservationIgnored private let reactions: Reactions
    @ObservationIgnored private let collections: Collections
    @ObservationIgnored private let postId: Int
    @ObservationIgnored private let feed: PostFeed
    @ObservationIgnored private let actions: Work
    @ObservationIgnored private let notify: (Toast) -> Void

    init(reactions: Reactions, collections: Collections, postId: Int, feed: PostFeed, actions: Work, notify: @escaping (Toast) -> Void) {
        self.reactions = reactions
        self.collections = collections
        self.postId = postId
        self.feed = feed
        self.actions = actions
        self.notify = notify
    }

    /// 表态：照数据层说的，已经表过时提示，要扣鸡腿时先问，点赞直接做
    func react(_ comment: Comment, _ reaction: Reaction) {
        actions.launch { [self] in
            switch try await reactions.step(comment, reaction) {
            case .already(let message): notify(.hint(message))
            case .ask(let message): pending = PendingReaction(comment: comment, reaction: reaction, message: message)
            case .go: try await upvote(comment)
            }
        }
    }

    func cancel() {
        pending = nil
    }

    /// 确认了问的那次表态
    func confirm(_ confirmed: PendingReaction) {
        pending = nil
        actions.launch { [self] in
            let result = try await reactions.react(commentId: confirmed.comment.id, reaction: confirmed.reaction)
            feed.updateComment(confirmed.comment.id) { comment in
                switch confirmed.reaction {
                case .like:
                    comment.liked = true
                    comment.likeCount = result.count ?? comment.likeCount
                case .dislike:
                    comment.disliked = true
                    comment.dislikeCount = result.count ?? comment.dislikeCount
                case .upvote:
                    break
                }
            }
        }
    }

    /// 收藏或取消收藏：先更新界面，失败时恢复
    func toggleCollected() {
        let before = feed.content
        let target = !before.collected
        feed.setCollected(target, count: before.collectionCount + (target ? 1 : -1))
        actions.launch { [self] in
            do {
                let result = try await collections.set(postId: postId, collected: target)
                feed.setCollected(result.collected, count: result.count ?? feed.content.collectionCount)
            } catch {
                feed.setCollected(before.collected, count: before.collectionCount)
                throw error
            }
        }
    }

    /// 点赞：先更新界面，失败时恢复
    private func upvote(_ comment: Comment) async throws {
        feed.updateComment(comment.id) { comment in
            comment.upvoted = true
            comment.upvoteCount += 1
        }
        do {
            let result = try await reactions.react(commentId: comment.id, reaction: .upvote)
            feed.updateComment(comment.id) { comment in comment.upvoteCount = result.count ?? comment.upvoteCount }
        } catch {
            feed.updateComment(comment.id) { comment in
                comment.upvoted = false
                comment.upvoteCount -= 1
            }
            throw error
        }
    }
}
