@_spi(SiteAccess) import SeekXCore

/// 站点页面里带的信息：登录用户交给登录状态核对，是当前账号时未读数交给 `Unread`；分区交给分区
final class PageInfoReader {
    private let sessionStore: SessionStore
    private let categories: Categories
    private let unread: Unread

    init(sessionStore: SessionStore, categories: Categories, unread: Unread) {
        self.sessionStore = sessionStore
        self.categories = categories
        self.unread = unread
    }

    /// 读页面带的信息，sentAt 是请求发出前的 `SessionStore.logins`
    func take(_ info: PageInfo?, sentAt: Int) {
        guard let info else { return }
        if sessionStore.siteSays(info.account?.user, sentAt: sentAt), let account = info.account { take(account) }
        categories.take(info.categories)
    }

    /// 当前账号的未读数
    func take(_ account: MyAccount) {
        unread.update(account.unread)
    }
}
