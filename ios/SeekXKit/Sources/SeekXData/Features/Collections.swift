@_spi(SiteAccess) import SeekXCore
import Observation

/// 我的收藏：收藏的帖子，收藏和取消收藏帖子，收藏数。收藏数跟着站点页面和收藏操作更新，只放在内存里，换了账号或退出时回到不知道
@Observable
public final class Collections {
    /// 收藏了多少个帖子，没登录或还不知道时为 nil
    public private(set) var count: Int?

    @ObservationIgnored private let site: SiteClient
    @ObservationIgnored private let sessionStore: SessionStore

    init(site: SiteClient, sessionStore: SessionStore) {
        self.site = site
        self.sessionStore = sessionStore
        sessionStore.followIdentity { [weak self] _ in self?.count = nil }
    }

    /// 收藏的帖子的一页，page 是上一页给的 next，第一页为 nil
    public func posts(_ page: Int?) async throws -> ItemsPage<MemberPost, Int> {
        _ = try sessionStore.requireUser("登录后才能看收藏")
        let number = page ?? NodeSeek.firstPage
        return try await site.read(NodeSeek.collectionsUrl(page: number)) { try NodeSeek.parseCollections($0, page: number) }
    }

    /// 收藏或取消收藏帖子，站点拒绝时抛出站点的原话。成功后收藏数跟着加一或减一，下一个站点页面会带来站点的准确数
    public func set(postId: Int, collected: Bool) async throws -> CollectResult {
        let owner = sessionStore.identity
        let result = try NodeSeek.parseCollect(try await site.post(NodeSeek.collectRequest(postId: postId, collected: collected)))
        if owner == sessionStore.identity, let known = count { count = max(known + (result.collected ? 1 : -1), 0) }
        return result
    }

    /// 站点页面带的当前账号的收藏数
    func update(_ count: Int) {
        self.count = count
    }
}
