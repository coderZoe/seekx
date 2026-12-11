@_spi(SiteAccess) import SeekXCore
import Foundation

/// 论坛数据的入口：把各块业务组装起来，界面从这里拿到要用的那一块。在主线程建和用
public final class Forum {
    /// 手机上记着的账号和当前是哪一个，要显示登录状态的界面盯着它
    public let sessionStore = SessionStore()

    /// 站点令牌，每套网页数据一份
    private let siteTokens = SiteTokenStore()

    /// 每个账号一套的网页数据，一开始用当前账号那一套
    private let webData: WebData

    /// app 里的网页
    private let webViews: WebViews

    /// 站点请求的名额
    private let pacer = RequestPacer()

    /// app 的请求走哪条路：免代理直连、App 代理还是照系统网络
    private let connections = Connections()

    /// 网络配置：免代理直连、App 代理、系统网络，Cloudflare 节点，测站点连不连得上
    public let network: NetworkConfig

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

    /// 我的鸡腿和星辰
    public let wallet: Wallet

    /// 签到和今天的进度
    public let attendance: Attendance

    /// 对楼层表态
    public let reactions: Reactions

    /// 我的收藏
    public let collections: Collections

    /// 帖子里的投票
    public let votes: Votes

    /// 收款码和付款
    public let payments: Payments
    public let imageHost: ImageHost

    /// 我的资料：Bio、签名、Readme 和头像
    public let myProfile: MyProfile

    /// 抽奖开奖
    public let lotteries: Lotteries

    /// 用户的等级
    public let levels: MemberLevels

    /// 首页"全部"里显示哪些分区，存在站点上
    public let homeSections: HomeSections

    /// 账号与安全：改密码、两步验证、邮箱、Telegram、最近登录
    public let accountSecurity: AccountSecurity

    /// 站点的管理记录
    public let rulings: Rulings

    /// 我的邀请码和购买邀请码
    public let invites: Invites

    /// 合作商家和友站链接
    public let partners: Partners

    /// 未读数：站点页面带着它，app 显示期间定时查（`Unread.watch`）
    public let unread: Unread

    /// 私信
    public let chats: Chats

    /// 通知和通知里的楼层内容
    public let notices: Notices

    /// 手机的系统通知要提醒什么：后台查新消息，前台时看到的记成见过
    public let inboxAlerts: InboxAlerts

    /// 编辑器记住的选择，按账号记
    public let editorChoices: EditorChoices

    /// 没发出去的草稿，按账号存在本机
    public let drafts: Drafts

    /// 回帖、编辑楼层和主楼
    public let replies: Replies

    /// 发新帖
    public let newPosts: NewPosts

    /// 本机存的缓存，"我"页的清空缓存用
    public let cache: LocalCache

    /// 消息页上所有数字加起来，底部"消息"的角标用它：通知列表和系统通知没看过的条数，加上每个私信对方发来没看的条数，数不出几条的私信按 1 条算
    public var inboxUnread: Int {
        let lists = notices.lists
        let unreadNotices = NoticeTab.allCases.reduce(0) { $0 + lists.unread($1) }
        return unreadNotices + (chats.conversations ?? []).reduce(0) { $0 + ($1.unread ?? 1) }
    }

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
        webViews = WebViews(data: webData, connections: connections)
        verification = HumanVerification(webViews: webViews)
        site = SiteClient(webViews: webViews, webData: webData, tokens: siteTokens, pacer: pacer, verification: verification, connections: connections)
        let probe = SiteProbe(pacer: pacer, keys: connections.direct.keys, userAgent: { [webViews] in try await webViews.userAgent() }, cookies: { [site] url in await site.session.cookies.header(for: url) })
        network = NetworkConfig(connections: connections, watch: NetworkWatch(), probe: probe, proxySettings: ProxySettings())
        categories = Categories(site: site)
        let wallet = Wallet(site: site, sessionStore: sessionStore)
        self.wallet = wallet
        let collections = Collections(site: site, sessionStore: sessionStore)
        self.collections = collections
        unread = Unread(site: site, sessionStore: sessionStore)
        pageInfo = PageInfoReader(sessionStore: sessionStore, categories: categories, wallet: wallet, collections: collections, unread: unread)
        login = Login(site: site, webData: webData, siteTokens: siteTokens, verification: verification, sessionStore: sessionStore, webViews: webViews, pacer: pacer, pageInfo: pageInfo)
        let posts = Posts(site: site, sessionStore: sessionStore, pageInfo: pageInfo, searches: searches)
        self.posts = posts
        images = SiteImages(site: site, webViews: webViews, pacer: pacer)
        history = History(sessionStore: sessionStore, settings: settings)
        blockedPosts = BlockedPosts(sessionStore: sessionStore)
        blocks = Blocks(site: site, sessionStore: sessionStore)
        searchHistory = SearchHistory(sessionStore: sessionStore)
        let levels = MemberLevels(site: site)
        self.levels = levels
        members = Members(site: site, sessionStore: sessionStore, wallet: wallet, levels: levels, searches: searches, images: images)
        attendance = Attendance(site: site, sessionStore: sessionStore, wallet: wallet)
        reactions = Reactions(site: site, sessionStore: sessionStore, wallet: wallet, attendance: attendance)
        votes = Votes(site: site)
        payments = Payments(site: site, sessionStore: sessionStore, wallet: wallet)
        imageHost = ImageHost(site: site, sessionStore: sessionStore)
        myProfile = MyProfile(site: site, sessionStore: sessionStore, images: images)
        lotteries = Lotteries(site: site, sessionStore: sessionStore)
        homeSections = HomeSections(site: site, categories: categories, sessionStore: sessionStore)
        accountSecurity = AccountSecurity(site: site, sessionStore: sessionStore, webViews: webViews, pacer: pacer)
        rulings = Rulings(site: site, sessionStore: sessionStore, categories: categories)
        invites = Invites(site: site, sessionStore: sessionStore, wallet: wallet)
        partners = Partners(site: site)
        let chats = Chats(site: site, sessionStore: sessionStore, unread: unread)
        self.chats = chats
        let floors = FloorSnippets(sessionStore: sessionStore) { try await posts.page(postId: $0, page: $1) }
        let notices = Notices(site: site, sessionStore: sessionStore, floors: floors, unread: unread) { chats.systemConversation }
        self.notices = notices
        inboxAlerts = InboxAlerts(unread: unread, notices: notices, chats: chats, sessionStore: sessionStore)
        editorChoices = EditorChoices(sessionStore: sessionStore)
        let drafts = Drafts(sessionStore: sessionStore, settings: settings)
        self.drafts = drafts
        replies = Replies(site: site)
        newPosts = NewPosts(site: site, categories: categories, sessionStore: sessionStore)
        cache = LocalCache(images: images, webData: webData, snippets: floors, history: history, searchHistory: searchHistory, drafts: drafts)
    }

}
