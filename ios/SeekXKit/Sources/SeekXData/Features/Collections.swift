@_spi(SiteAccess) import SeekXCore

/// 我的收藏：收藏和取消收藏帖子
public final class Collections {
    private let site: SiteClient

    init(site: SiteClient) {
        self.site = site
    }

    /// 收藏或取消收藏帖子，站点拒绝时抛出站点的原话
    public func set(postId: Int, collected: Bool) async throws -> CollectResult {
        try NodeSeek.parseCollect(try await site.post(NodeSeek.collectRequest(postId: postId, collected: collected)))
    }
}
