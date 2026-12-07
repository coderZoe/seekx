@_spi(SiteAccess) import SeekXCore
import Foundation

/// 帖子：首页和分区的列表、推荐阅读、搜索、帖子的一页。这些都是站点页面，页面带的信息交给 `PageInfoReader`
public final class Posts {
    private let site: SiteClient
    private let sessionStore: SessionStore
    private let pageInfo: PageInfoReader
    private let searches: SearchPacing

    init(site: SiteClient, sessionStore: SessionStore, pageInfo: PageInfoReader, searches: SearchPacing) {
        self.site = site
        self.sessionStore = sessionStore
        self.pageInfo = pageInfo
        self.searches = searches
    }

    /// 帖子列表的一页，category 为 nil 时是首页；page 是上一页给的 next，第一页不传
    public func list(category: String?, sort: Sort, page: Int? = nil) async throws -> PostListPage {
        let number = page ?? NodeSeek.firstPage
        return try await listPage(NodeSeek.listUrl(category: category, page: number, sort: sort), page: number)
    }

    /// 推荐阅读（站点的精品帖）的一页；page 是上一页给的 next，第一页不传
    public func award(sort: Sort, page: Int? = nil) async throws -> PostListPage {
        let number = page ?? NodeSeek.firstPage
        return try await listPage(NodeSeek.awardUrl(page: number, sort: sort), page: number)
    }

    /// 搜索结果的一页，category 为 nil 时搜全部分区，未登录时抛出 `loginRequired`；page 是上一页给的 next，第一页不传。
    /// 和找人共用站点的搜索限速（`SearchPacing`），离上次搜索太近时先等够
    public func search(query: String, category: String?, page: Int? = nil) async throws -> PostListPage {
        _ = try sessionStore.requireUser("登录后才能搜索")
        let number = page ?? NodeSeek.firstPage
        return try await searches.search { try await listPage(NodeSeek.searchUrl(query: query, category: category, page: number), page: number) }
    }

    /// 帖子的第 page 页
    public func page(postId: Int, page: Int) async throws -> PostPage {
        let sentAt = sessionStore.logins
        let (info, post) = try await site.read(NodeSeek.postUrl(postId: postId, page: page)) { html in
            (NodeSeek.parsePageInfo(html), NodeSeek.parsePost(html))
        }
        pageInfo.take(info, sentAt: sentAt)
        guard let post else { throw DataError.gone("帖子不存在") }
        return post
    }

    private func listPage(_ address: SiteAddress, page: Int) async throws -> PostListPage {
        let sentAt = sessionStore.logins
        let (info, list) = try await site.read(address) { html in
            (NodeSeek.parsePageInfo(html), NodeSeek.parsePostList(html, page: page))
        }
        pageInfo.take(info, sentAt: sentAt)
        return list
    }
}
