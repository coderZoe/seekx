import SeekXCore

/// 帖子列表里哪些帖子显示：作者被屏蔽的、左滑屏蔽了的不显示，开着"隐藏高权限帖"时阅读等级比我高的不显示，开着"不显示置顶帖"时置顶帖不显示
public struct PostFilter {
    let blocks: BlockList
    let blockedPosts: Records<Int, BlockedPost>
    /// 开着"隐藏高权限帖"时我的等级，没登录和登录已失效都算 0 级；关着时为 nil
    let myLevel: Int?
    let hidePinned: Bool

    public func shows(_ post: PostSummary) -> Bool {
        !hidden(post) && !(hidePinned && post.pinned) && !aboveMe(post)
    }

    /// 轮播里的置顶帖：不显示置顶帖时一个都不显示，别的照屏蔽
    public func showsRotating(_ post: PostSummary) -> Bool {
        !hidePinned && !hidden(post)
    }

    private func hidden(_ post: PostSummary) -> Bool { blocks.hides(post.authorUid) || blockedPosts.contains(post.id) }

    private func aboveMe(_ post: PostSummary) -> Bool { myLevel.map { NodeSeek.aboveLevel(post.readLimit, level: $0) } ?? false }
}
