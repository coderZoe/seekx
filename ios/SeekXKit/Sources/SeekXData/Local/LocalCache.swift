import Foundation

/// 本机存的缓存：图片、网页自己的缓存、通知里存的楼层内容、浏览历史、搜索历史和草稿，所有账号的一起算；
/// 登录状态（含网页的 Cookie）、记住的账号密码、设置和屏蔽的帖子不算
public final class LocalCache {
    private let images: SiteImages
    private let webData: WebData
    private let snippets: FloorSnippets
    private let history: History
    private let searchHistory: SearchHistory
    private let drafts: Drafts

    init(images: SiteImages, webData: WebData, snippets: FloorSnippets, history: History, searchHistory: SearchHistory, drafts: Drafts) {
        self.images = images
        self.webData = webData
        self.snippets = snippets
        self.history = history
        self.searchHistory = searchHistory
        self.drafts = drafts
    }

    /// 一共占多少字节
    public func bytes() async -> Int {
        let web = await Task.detached { WebData.cachedBytes() }.value
        return images.storedBytes + web + snippets.storedBytes() + history.storedBytes() + searchHistory.storedBytes() + drafts.storedBytes()
    }

    /// 全部清掉
    public func clear() async {
        await webData.clearCaches()
        images.clear()
        snippets.clearAll()
        history.clearAll()
        searchHistory.clearAll()
        drafts.clearAll()
    }
}
