@_spi(SiteAccess) import SeekXCore

/// 发新帖，照网页发帖页。能选的板块见 `Categories.postable`，草稿见 `Drafts`
public final class NewPosts {
    private let site: SiteClient
    private let categories: Categories
    private let sessionStore: SessionStore

    init(site: SiteClient, categories: Categories, sessionStore: SessionStore) {
        self.site = site
        self.categories = categories
        self.sessionStore = sessionStore
    }

    /// 发帖和编辑主楼时能选的阅读限制，跟着登录的账号的等级变
    public var readLimits: [ReadLimit?] {
        NodeSeek.readLimitChoices(myLevel: sessionStore.session.level)
    }

    /// 打开发帖页时调：还不知道有哪些分区时取一页
    public func prepare() async throws {
        try await categories.ensureKnown()
    }

    /// 发布，返回新帖的 id，认不出时为 nil
    public func publish(title: String, category: SeekXCore.Category, readLimit: ReadLimit?, content: String) async throws -> Int? {
        try NodeSeek.parseNewPost(try await site.post(NodeSeek.newPostRequest(title: title, category: category.key, readLimit: readLimit, content: content)))
    }
}
