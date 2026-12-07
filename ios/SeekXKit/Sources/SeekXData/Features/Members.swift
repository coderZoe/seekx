@_spi(SiteAccess) import SeekXCore

/// 用户：按名字找人
public final class Members {
    private let site: SiteClient
    private let sessionStore: SessionStore
    private let searches: SearchPacing

    init(site: SiteClient, sessionStore: SessionStore, searches: SearchPacing) {
        self.site = site
        self.sessionStore = sessionStore
        self.searches = searches
    }

    /// 按名字找人，未登录时抛出 `loginRequired`；和搜帖子共用站点的搜索限速（`SearchPacing`），离上次搜索太近时先等够
    public func find(_ name: String) async throws -> [MemberSummary] {
        _ = try sessionStore.requireUser("登录后才能找人")
        return try await searches.search { try await site.read(NodeSeek.findMembersUrl(name)) { try NodeSeek.parseMemberList($0) } }
    }
}
