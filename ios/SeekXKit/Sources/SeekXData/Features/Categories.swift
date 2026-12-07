@_spi(SiteAccess) import SeekXCore
import Foundation
import Observation

/// 站点的分区：记住最近一个站点页面带的分区
@Observable
public final class Categories {
    @ObservationIgnored private let site: SiteClient

    /// 全部分区，和网页的分区列表一样；还没读到过站点页面时是空的
    public private(set) var all: [SeekXCore.Category] = []

    init(site: SiteClient) {
        self.site = site
    }

    /// 发帖能选的分区
    public var postable: [SeekXCore.Category] { NodeSeek.postingCategories(all) }

    /// 搜帖子能选的分区，和网页搜索框里的一样
    public var searchable: [SeekXCore.Category] { NodeSeek.searchCategories(all) }

    /// 还不知道有哪些分区时取一页站点页面
    public func ensureKnown() async throws {
        guard all.isEmpty else { return }
        if let info = try await site.read(NodeSeek.newPostPage, parse: NodeSeek.parsePageInfo) {
            take(info.categories)
        }
    }

    func take(_ categories: [SeekXCore.Category]) {
        if !categories.isEmpty { all = categories }
    }
}

/// 站点页面里带的信息：登录用户交给登录状态核对，分区交给分区
final class PageInfoReader {
    private let sessionStore: SessionStore
    private let categories: Categories

    init(sessionStore: SessionStore, categories: Categories) {
        self.sessionStore = sessionStore
        self.categories = categories
    }

    /// 读页面带的信息，sentAt 是请求发出前的 `SessionStore.logins`
    func take(_ info: PageInfo?, sentAt: Int) {
        guard let info else { return }
        _ = sessionStore.siteSays(info.account?.user, sentAt: sentAt)
        categories.take(info.categories)
    }
}
