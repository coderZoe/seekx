@_spi(SiteAccess) import SeekXCore

/// 站点的管理记录：从新到旧一页页取，要登录
public final class Rulings {
    private let site: SiteClient
    private let sessionStore: SessionStore
    private let categories: Categories

    init(site: SiteClient, sessionStore: SessionStore, categories: Categories) {
        self.site = site
        self.sessionStore = sessionStore
        self.categories = categories
    }

    /// 管理记录的一页，page 是上一页给的 next，第一页为 nil；动作里的版块名照站点的分区列表写
    public func page(_ page: Int?) async throws -> ItemsPage<Ruling, Int> {
        _ = try sessionStore.requireUser("登录后才能看管理记录")
        try await categories.ensureKnown()
        let number = page ?? NodeSeek.firstPage
        let known = categories.all
        return try await site.read(NodeSeek.rulingsUrl(number)) { try NodeSeek.parseRulings($0, page: number, categories: known) }
    }
}
