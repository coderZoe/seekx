@_spi(SiteAccess) import SeekXCore

/// 用户：一个人的资料，按名字找人
public final class Members {
    private let site: SiteClient
    private let sessionStore: SessionStore
    private let wallet: Wallet
    private let levels: MemberLevels
    private let searches: SearchPacing

    init(site: SiteClient, sessionStore: SessionStore, wallet: Wallet, levels: MemberLevels, searches: SearchPacing) {
        self.site = site
        self.sessionStore = sessionStore
        self.wallet = wallet
        self.levels = levels
        self.searches = searches
    }

    /// 一个人的完整资料，顺带记下他现在的等级。是自己时，登录状态里的名字、等级和钱包里的余额跟着更新
    @discardableResult
    public func load(_ uid: Int) async throws -> Member {
        let owner = sessionStore.identity
        let member = try await site.read(NodeSeek.memberUrl(uid)) { try NodeSeek.parseMember($0) }
        levels.record(member.uid, member.level)
        if owner == sessionStore.identity, owner.uid == member.uid {
            sessionStore.refresh(member.uid) { CurrentUser(uid: $0.uid, name: member.name, level: member.level, admin: $0.admin) }
            wallet.update(Balance(coin: member.coin, stardust: member.stardust))
        }
        return member
    }

    /// 按名字找人，未登录时抛出 `loginRequired`；和搜帖子共用站点的搜索限速（`SearchPacing`），离上次搜索太近时先等够
    public func find(_ name: String) async throws -> [MemberSummary] {
        _ = try sessionStore.requireUser("登录后才能找人")
        return try await searches.search { try await site.read(NodeSeek.findMembersUrl(name)) { try NodeSeek.parseMemberList($0) } }
    }
}
