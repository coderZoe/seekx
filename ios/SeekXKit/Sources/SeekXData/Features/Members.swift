@_spi(SiteAccess) import SeekXCore

/// 用户：一个人的资料，主页上的列表、关注，按名字找人，我的关注和粉丝
public final class Members {
    private let site: SiteClient
    private let sessionStore: SessionStore
    private let wallet: Wallet
    private let levels: MemberLevels
    private let searches: SearchPacing
    private let images: SiteImages

    init(site: SiteClient, sessionStore: SessionStore, wallet: Wallet, levels: MemberLevels, searches: SearchPacing, images: SiteImages) {
        self.site = site
        self.sessionStore = sessionStore
        self.wallet = wallet
        self.levels = levels
        self.searches = searches
        self.images = images
    }

    /// 向站点核对这个人的头像，换了就存下新的，各处显示着的跟着换；进他的主页时在后台做
    public func refreshAvatar(_ uid: Int) async {
        await SiteWork.run(.prefetch("头像")) { await images.refresh(NodeSeek.avatarUrl(uid)) }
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

    /// 按完整的名字找 uid，和网页点 @名字 一样，名字要一字不差。没有这个用户时为 nil
    public func uidOf(_ name: String) async throws -> Int? {
        guard let target = try await site.redirectTarget(NodeSeek.memberByNameUrl(name)) else { return nil }
        if case .member(let uid) = NodeSeek.siteLink(target) { return uid }
        return nil
    }

    /// uid 的主题帖的一页，page 是上一页给的 next，第一页为 nil
    public func posts(_ uid: Int, page: Int?) async throws -> ItemsPage<MemberPost, Int> {
        let number = page ?? NodeSeek.firstPage
        return try await site.read(NodeSeek.memberPostsUrl(uid, page: number)) { try NodeSeek.parseMemberPosts($0, page: number) }
    }

    /// uid 的评论的一页，page 是上一页给的 next，第一页为 nil
    public func comments(_ uid: Int, page: Int?) async throws -> ItemsPage<MemberComment, Int> {
        let number = page ?? NodeSeek.firstPage
        return try await site.read(NodeSeek.memberCommentsUrl(uid, page: number)) { try NodeSeek.parseMemberComments($0, page: number) }
    }

    /// 关注或取消关注，站点拒绝时抛出 SiteRefusal
    public func setFollowed(_ uid: Int, _ followed: Bool) async throws {
        _ = try sessionStore.requireUser("登录后才能关注")
        try NodeSeek.checkAccepted(try await site.post(NodeSeek.followRequest(uid, followed: followed)))
    }

    /// 我关注的人，一次取全部
    public func following() async throws -> [MemberSummary] {
        _ = try sessionStore.requireUser("登录后才能看关注")
        return try await site.read(NodeSeek.followingUrl) { try NodeSeek.parseMemberList($0) }
    }

    /// 关注我的人，一次取全部
    public func followers() async throws -> [MemberSummary] {
        _ = try sessionStore.requireUser("登录后才能看粉丝")
        return try await site.read(NodeSeek.followersUrl) { try NodeSeek.parseMemberList($0) }
    }

    /// 按名字找人，未登录时抛出 `loginRequired`；和搜帖子共用站点的搜索限速（`SearchPacing`），离上次搜索太近时先等够
    public func find(_ name: String) async throws -> [MemberSummary] {
        _ = try sessionStore.requireUser("登录后才能找人")
        return try await searches.search { try await site.read(NodeSeek.findMembersUrl(name)) { try NodeSeek.parseMemberList($0) } }
    }
}
