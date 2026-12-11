import Foundation
import SeekXCore

private let fileName = "blocked-posts.json"

/// 屏蔽的一个帖子，屏蔽时从列表的卡片记下：标题、分区、作者和卡片上的最后回复时间
nonisolated public struct BlockedPost: Codable, Hashable, Sendable {
    public let postId: Int
    public let title: String
    public let category: String?
    public let authorUid: Int?
    public let authorName: String?
    public let lastActive: Date?
}

/// 屏蔽的帖子，由 app 自己做：在首页、推荐阅读的列表里左滑屏蔽，这两个列表里就不显示；按身份存在本机，最多 `maxBlockedPosts` 个。
/// 要显示它们的界面盯着它
public final class BlockedPosts: ObservableObject {
    private let records: IdentityRecords<Int, BlockedPost>

    init(sessionStore: SessionStore) {
        records = IdentityRecords(sessionStore: sessionStore, fileName: fileName, limit: maxBlockedPosts, key: \.postId)
        records.willChange = { [weak self] in self?.objectWillChange.send() }
    }

    /// 当前身份屏蔽的帖子，最近屏蔽的在前
    public var posts: Records<Int, BlockedPost> { records.records }

    public func block(_ post: PostSummary) {
        records.put(post.id) { _ in
            BlockedPost(postId: post.id, title: post.title, category: post.categoryName, authorUid: post.authorUid, authorName: post.authorName, lastActive: post.lastActive)
        }
    }

    public func unblock(_ postId: Int) {
        records.remove([postId])
    }
}
