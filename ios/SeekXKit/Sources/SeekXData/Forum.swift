@_spi(SiteAccess) import SeekXCore
import Foundation

/// 论坛数据的入口：把各块业务组装起来，界面从这里拿到要用的那一块。在主线程建和用
public final class Forum {
    /// 手机上记着的账号和当前是哪一个
    private let sessionStore = SessionStore()

    /// 站点令牌，每套网页数据一份
    private let siteTokens = SiteTokenStore()

    /// 每个账号一套的网页数据，一开始用当前账号那一套
    private let webData: WebData

    /// app 里的网页
    private let webViews: WebViews

    /// 站点请求的名额
    private let pacer = RequestPacer()

    /// 站点的 Cloudflare 人机验证：要用户点的时候，app 最外层把验证页盖在当前页面上
    public let verification: HumanVerification

    private let site: SiteClient

    /// 站点的分区
    public let categories: Categories

    private let pageInfo: PageInfoReader

    /// 找人和搜帖子共用的站点搜索限速
    private let searches = SearchPacing()

    /// 登录状态、登录和退出、记住的账号
    public let login: Login

    /// 帖子列表、搜索、帖子页
    public let posts: Posts

    /// 显示站点图片用的加载
    public let images: SiteImages

    /// app 的设置
    public let settings = Settings()

    /// 浏览历史
    public let history: History

    /// 左滑屏蔽的帖子
    public let blockedPosts: BlockedPosts

    /// 我的屏蔽名单
    public let blocks: Blocks

    /// 首页搜索的搜索历史
    public let searchHistory: SearchHistory

    /// 用户
    public let members: Members

    /// 签到
    public let attendance: Attendance

    /// 对楼层表态
    public let reactions: Reactions

    /// 我的收藏
    public let collections: Collections

    /// 帖子里的投票
    public let votes: Votes

    /// 收款码和付款
    public let payments: Payments

    /// 用户的等级
    public let levels: MemberLevels

    /// 帖子列表里哪些帖子显示：跟着屏蔽名单、屏蔽的帖子、设置和登录状态变
    public var postFilter: PostFilter {
        PostFilter(
            blocks: blocks.list,
            blockedPosts: blockedPosts.posts,
            myLevel: settings.hideHighLevelPosts ? sessionStore.session.level : nil,
            hidePinned: settings.hidePinnedPosts
        )
    }

    public init() {
        webData = WebData(tokens: siteTokens)
        webData.selected = sessionStore.webData
        webViews = WebViews(data: webData)
        verification = HumanVerification(webViews: webViews)
        site = SiteClient(webViews: webViews, webData: webData, tokens: siteTokens, pacer: pacer, verification: verification)
        categories = Categories(site: site)
        pageInfo = PageInfoReader(sessionStore: sessionStore, categories: categories)
        login = Login(site: site, webData: webData, siteTokens: siteTokens, verification: verification, sessionStore: sessionStore, webViews: webViews, pacer: pacer)
        posts = Posts(site: site, sessionStore: sessionStore, pageInfo: pageInfo, searches: searches)
        images = SiteImages(site: site, webViews: webViews)
        history = History(sessionStore: sessionStore, settings: settings)
        blockedPosts = BlockedPosts(sessionStore: sessionStore)
        blocks = Blocks(site: site, sessionStore: sessionStore)
        searchHistory = SearchHistory(sessionStore: sessionStore)
        members = Members(site: site, sessionStore: sessionStore, searches: searches)
        attendance = Attendance(site: site)
        reactions = Reactions(site: site, attendance: attendance)
        collections = Collections(site: site)
        votes = Votes(site: site)
        payments = Payments(site: site, sessionStore: sessionStore)
        levels = MemberLevels(site: site)
    }

}
