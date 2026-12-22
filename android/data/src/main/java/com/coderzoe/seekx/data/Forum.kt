package com.coderzoe.seekx.data

import android.content.Context
import android.os.SystemClock
import coil3.ImageLoader
import coil3.PlatformContext
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.StateFlow
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient

/** 论坛数据的入口：把各块业务组装起来，界面从这里拿到要用的那一块。要在主线程建：每个账号一套的网页数据只能在主线程打开 */
class Forum(context: Context) {
    /** 本机数据先升到现在的格式，下面各块再去读 */
    init {
        upgradeLocalData(context)
    }

    /** 不随页面结束的工作 */
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    /** 用户亲手触发的写操作（回复、点赞、转账、改密码这些）在这里做：从发出去到记下结果是一件事，中途离开页面也做完 */
    val actionScope: CoroutineScope get() = scope

    /** 这台手机上 app 自己的设置 */
    val settings = Settings(context)

    /** 手机上记着的账号和当前是哪一个 */
    private val sessionStore = SessionStore(context)

    /** app 里网页用的临时网页数据 */
    private val webData = WebData()

    /** app 的请求走哪条路：免代理直连、App 代理还是照系统网络 */
    private val connections = Connections(DirectConnection(OkHttpClient()), AppProxy(scope), scope)

    /** app 里的网页，深浅色跟着外观设置 */
    private val webViews = WebViews(context, settings, webData, connections)

    /** 站点请求的名额 */
    private val pacer = RequestPacer(scope, SystemClock::elapsedRealtime)

    /** 站点的 Cloudflare 人机验证：要用户点的时候，app 最外层把验证页盖在当前页面上 */
    val verification = HumanVerification(webViews, webData)

    private val site = SiteClient(context, webViews, webData, sessionStore, pacer, verification, connections)

    /** 网络配置：免代理直连、App 代理、系统网络，Cloudflare 节点，测站点连不连得上 */
    val network = NetworkConfig(context, SiteProbe(pacer, connections.direct, { site.userAgent }, ::cookieHeader), connections, scope)
    private val siteImages = SiteImages({ site.http }, pacer)
    private val accountStorage = AccountStorage(context, sessionStore, scope)

    /** 站点说的没看过的私信、回复和 @我，哪一项变了就重新取消息页里对应的列表；app 显示期间定时查 */
    val unread = Unread(site, sessionStore, scope)

    /** 我的余额、鸡腿和星辰流水、转星辰 */
    val wallet = Wallet(site, sessionStore, scope)

    /** 我的收藏 */
    val collections = Collections(site, sessionStore, scope)

    /** 站点的分区 */
    val categories = Categories(site)

    private val pageInfo = PageInfoReader(sessionStore, wallet, collections, unread, categories)

    /** 记住的账号密码：登录时记下或忘掉，改密码后换成新的 */
    private val credentials = CredentialStore(context)

    /** 登录状态、登录和退出、记住的账号 */
    val login = Login(site, webViews, webData, pacer, verification, credentials, sessionStore, pageInfo, scope)

    /** 找人和搜帖子共用的站点搜索限速 */
    private val searches = SearchPacing()

    /** 帖子列表、搜索、帖子页 */
    val posts = Posts(site, sessionStore, pageInfo, searches)

    /** 回帖和编辑 */
    val replies = Replies(site)

    /** 发新帖：能选的板块、发布 */
    val newPosts = NewPosts(site, categories, sessionStore, scope)

    /** 我的资料：Bio、签名、Readme 和头像 */
    val myProfile = MyProfile(context, site, sessionStore, siteImages)

    /** 账号与安全：改密码、两步验证 */
    val accountSecurity = AccountSecurity(context, webViews, webData, pacer, site, sessionStore, credentials, scope)

    /** 自定义首页版块：哪些分区在首页"全部"里显示，存在站点上，取到的放在内存里 */
    val homeSections = HomeSections(site, categories, sessionStore, scope)

    /** 站点的管理记录 */
    val rulings = Rulings(site, sessionStore, categories)

    /** 站点的合作商家和友站链接 */
    val partners = Partners(site)

    /** 签到和今天的进度 */
    val attendance = Attendance(site, sessionStore, accountStorage, wallet, scope)

    /** 点赞、投喂鸡腿、反对 */
    val reactions = Reactions(site, sessionStore, wallet, attendance)

    /** 帖子里的投票 */
    val votes = Votes(site)

    /** 帖子里的收款码：付款情况、付款、生成 */
    val payments = Payments(site, sessionStore, wallet)

    /** 抽奖开奖：算出中奖名单 */
    val lotteries = Lotteries(site, sessionStore)

    /** 私信 */
    val chats = Chats(site, sessionStore, unread, scope)

    private val floorSnippets = FloorSnippets(accountStorage, sessionStore, scope, posts::page)

    /** 通知和通知里的楼层内容 */
    val notices = Notices(site, sessionStore, floorSnippets, unread, chats.systemConversation, scope)

    /** 消息页上所有数字加起来，底部"消息"的角标 */
    val inboxUnread = InboxUnread(notices, chats, scope)

    /** 系统通知要提醒什么：后台查新消息，按账号记着见过和提醒过的 */
    val inboxAlerts = InboxAlerts(unread, notices, chats, sessionStore, accountStorage, scope)

    /** 楼层作者的等级，按 uid 查，查到的记在内存里 */
    val levels = MemberLevels(site, scope)

    /** 用户主页、关注和找人 */
    val members = Members(site, sessionStore, wallet, levels, searches, siteImages)

    /** 我的屏蔽名单 */
    val blocks = Blocks(site, sessionStore, scope)

    /** 没发出去的发帖、回复、编辑草稿，按账号存在本机 */
    val drafts = Drafts(accountStorage, sessionStore, settings, scope)

    /** 编辑器记住的选择，按账号记 */
    val editorChoices = EditorChoices(accountStorage)

    /** 浏览历史，按身份存在本机 */
    val history = History(accountStorage, sessionStore, settings, scope)

    /** 首页搜索框的搜索历史，按账号存在本机 */
    val searchHistory = SearchHistory(accountStorage, sessionStore, scope)

    /** 本机存的缓存：图片、网页自己的缓存、通知里的楼层内容、浏览历史、搜索历史和草稿，能看占了多少、能清空 */
    val cache = LocalCache(context, siteImages, webViews, floorSnippets, history, searchHistory, drafts)

    /** 屏蔽的帖子，只在首页和推荐阅读的列表里不显示，按身份存在本机 */
    val blockedPosts = BlockedPosts(accountStorage, sessionStore, scope)

    /** 帖子列表里哪些帖子显示 */
    val postFilter: StateFlow<PostFilter> = postFilter(blocks, blockedPosts, settings, sessionStore.session, scope)

    /** 我的邀请码和购买 */
    val invites = Invites(site, sessionStore, wallet)

    /** 发帖和回复时上传图片用的图床 */
    val images = ImageHost(context, site, sessionStore, scope)

    /** 刷新过的图片地址和刷新了几次，界面把次数带进图片请求，刷新后正在显示的那张跟着换 */
    val imageVersions: StateFlow<Map<String, Int>> = siteImages.refreshed

    /** 当前身份带给 host 的 Cookie，没有时为 null */
    private fun cookieHeader(host: String): String? =
        site.session.cookies.loadForRequest("https://$host/".toHttpUrl()).joinToString("; ") { "${it.name}=${it.value}" }.ifEmpty { null }

    /** 显示站点图片用的加载器，和原生请求共用连接和 Cookie */
    fun imageLoader(context: PlatformContext): ImageLoader = siteImages.loader(context)
}
