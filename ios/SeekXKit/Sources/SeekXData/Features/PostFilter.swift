import Combine
import SeekXCore

/// 帖子列表里哪些帖子显示：作者被屏蔽的、左滑屏蔽了的不显示，开着"隐藏高权限帖"时阅读等级比我高的不显示，开着"不显示置顶帖"时置顶帖不显示。
/// 列表盯着它：屏蔽名单、屏蔽的帖子、这两个设置、登录状态变了都会通知，列表重画时按当时的样子判断
public final class PostFilter: ObservableObject {
    private let blocks: Blocks
    private let blockedPosts: BlockedPosts
    private let settings: Settings
    private let sessionStore: SessionStore
    private var changes: AnyCancellable?

    init(blocks: Blocks, blockedPosts: BlockedPosts, settings: Settings, sessionStore: SessionStore) {
        self.blocks = blocks
        self.blockedPosts = blockedPosts
        self.settings = settings
        self.sessionStore = sessionStore
        changes = Publishers.MergeMany(
            blocks.$list.dropFirst().map { _ in }.eraseToAnyPublisher(),
            blockedPosts.objectWillChange.eraseToAnyPublisher(),
            settings.$hideHighLevelPosts.dropFirst().map { _ in }.eraseToAnyPublisher(),
            settings.$hidePinnedPosts.dropFirst().map { _ in }.eraseToAnyPublisher(),
            sessionStore.$session.dropFirst().map { _ in }.eraseToAnyPublisher()
        )
        .sink { [weak self] in self?.objectWillChange.send() }
    }

    public func shows(_ post: PostSummary) -> Bool {
        !hidden(post) && !(settings.hidePinnedPosts && post.pinned) && !aboveMe(post)
    }

    /// 轮播里的置顶帖：不显示置顶帖时一个都不显示，别的照屏蔽
    public func showsRotating(_ post: PostSummary) -> Bool {
        !settings.hidePinnedPosts && !hidden(post)
    }

    private func hidden(_ post: PostSummary) -> Bool { blocks.list.hides(post.authorUid) || blockedPosts.posts.contains(post.id) }

    /// 开着"隐藏高权限帖"时按我的等级比，没登录和登录已失效都算 0 级
    private func aboveMe(_ post: PostSummary) -> Bool {
        settings.hideHighLevelPosts && NodeSeek.aboveLevel(post.readLimit, level: sessionStore.session.level)
    }
}
