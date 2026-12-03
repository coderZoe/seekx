package com.coderzoe.seekx

import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.setValue
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavKey
import com.coderzoe.seekx.core.LotteryDraw
import com.coderzoe.seekx.data.CheckedSite
import com.coderzoe.seekx.data.NoticeTab
import com.coderzoe.seekx.feature.profile.FollowTab
import com.coderzoe.seekx.ui.CardAnchor
import com.coderzoe.seekx.ui.PostTarget
import kotlinx.serialization.Serializable

/** 页面 */
@Serializable
internal sealed interface Route : NavKey {
    @Serializable
    data object Main : Route

    /** 登录页：uid 是要重新登录的账号（填好它记住的账号密码），添加账号时为 null；note 是打开时要告诉用户的话 */
    @Serializable
    data class Login(val uid: Long? = null, val note: String? = null) : Route

    /** 帖子页，instance 让同一个帖子打开多次时各是各的 */
    @Serializable
    data class Post(val postId: Long, val title: String?, val floor: Int?, val commentCount: Int?, val instance: Long) : Route {
        val target: PostTarget get() = PostTarget(postId, title, floor, commentCount)
    }

    @Serializable
    data class Notices(val tab: NoticeTab) : Route

    @Serializable
    data class Chat(val uid: Long, val name: String?) : Route

    @Serializable
    data class Profile(val uid: Long, val name: String?) : Route

    @Serializable
    data class Follows(val tab: FollowTab) : Route

    @Serializable
    data object FindMembers : Route

    @Serializable
    data object Collections : Route

    @Serializable
    data object CoinRecords : Route

    @Serializable
    data object StardustRecords : Route

    @Serializable
    data object History : Route

    @Serializable
    data object Invite : Route

    @Serializable
    data object Rulings : Route

    @Serializable
    data object LotteryMaker : Route

    @Serializable
    data object Providers : Route

    @Serializable
    data object Friends : Route

    @Serializable
    data object ImageHost : Route

    @Serializable
    data object Blocks : Route

    /** focus 是从设置搜索点进来时要闪一下的那一行的标题 */
    @Serializable
    data class CheckIn(val focus: String? = null) : Route

    @Serializable
    data object QuickTools : Route

    @Serializable
    data object Award : Route

    /** focus 是从设置搜索点进来时要闪一下的那一行的标题 */
    @Serializable
    data class GeneralSettings(val focus: String? = null) : Route

    /** focus 是从设置搜索点进来时要闪一下的那一行的标题 */
    @Serializable
    data class NotificationSettings(val focus: String? = null) : Route

    /** focus 是从设置搜索点进来时要闪一下的那一行的标题 */
    @Serializable
    data class Network(val focus: String? = null) : Route

    @Serializable
    data object CloudflareAddress : Route

    /** 网络配置里 App 代理的服务器 */
    @Serializable
    data object ProxyServer : Route

    /** 网络配置里一个站点上次测出来的每一步 */
    @Serializable
    data class SiteCheck(val site: CheckedSite) : Route

    @Serializable
    data object EditProfile : Route

    @Serializable
    data object AccountSecurity : Route

    @Serializable
    data object ChangePassword : Route

    @Serializable
    data object TwoFactor : Route

    @Serializable
    data object Email : Route

    @Serializable
    data object Telegram : Route

    @Serializable
    data object SignInHistory : Route

    /** focus 是从设置搜索点进来时要闪一下的那一行的标题 */
    @Serializable
    data class About(val focus: String? = null) : Route

    @Serializable
    data object AboutNodeSeek : Route

    @Serializable
    data object Privacy : Route

    @Serializable
    data object Licenses : Route

    /** 一项开源许可的原文，name 是开源许可页上的名字 */
    @Serializable
    data class License(val name: String) : Route

    @Serializable
    data object BlockSearch : Route

    /** 发帖页，category 是先选好的板块（首页正在看的分区），没有时为 null */
    @Serializable
    data class NewPost(val category: String?) : Route

    /** 开奖页，参数就是开奖链接里的那几项 */
    @Serializable
    data class Lottery(val postId: Long, val revealTime: Long, val count: Int, val start: Int, val removeDuplicated: Boolean) : Route {
        val draw: LotteryDraw get() = LotteryDraw(postId, revealTime, count, start, removeDuplicated)
    }
}

/** 弹着的用户卡片是谁：uid 和名字至少知道一个；anchor 是被点的那一块，卡片挨着它放 */
internal data class CardTarget(val uid: Long?, val name: String?, val anchor: CardAnchor?) {
    companion object {
        /** 页面重建时恢复卡片：只存 uid 和名字，恢复后卡片停在顶部 */
        val Saver = Saver<CardTarget?, List<Any?>>(
            save = { target -> target?.let { listOf(it.uid, it.name) } },
            restore = { CardTarget(it[0] as Long?, it[1] as String?, anchor = null) },
        )
    }
}

/** 底部栏的一格和它的名字 */
internal enum class Tab(val label: String) { Home("首页"), Award("推荐"), Mail("邮箱"), Messages("消息"), Account("我") }

/** app 的页面跳转：主页面在看底部栏的哪一格、压上一页、关掉一页、弹出和收起用户卡片 */
internal class Navigator(private val backStack: NavBackStack<Route>, card: MutableState<CardTarget?>, tab: MutableState<Tab>) {
    /** 弹着的用户卡片，没有时为 null */
    var card by card
        private set

    /** 主页面在看底部栏的哪一格 */
    var tab by tab

    /** 只有主页面，没有别的页面压在上面 */
    val atMain: Boolean get() = backStack.size == 1

    fun push(route: Route) {
        backStack.add(route)
    }

    fun close(route: Route) {
        backStack.remove(route)
    }

    /** 把 route 那一页换成帖子页 */
    fun replaceWithPost(route: Route, target: PostTarget) {
        backStack[backStack.indexOf(route)] = postRoute(target)
    }

    /** 打开帖子，正开着这个帖子时不再叠一层 */
    fun openPost(target: PostTarget) {
        if ((backStack.last() as? Route.Post)?.postId != target.postId) push(postRoute(target))
    }

    /** 弹出用户卡片，挨着 anchor 放；uid 为 null 时只知道名字，name 为 null 时只知道 uid */
    fun openUser(uid: Long?, name: String?, anchor: CardAnchor?) {
        card = CardTarget(uid, name, anchor)
    }

    fun closeCard() {
        card = null
    }

    /** 打开用户主页，正开着这个人的主页时不再叠一层 */
    fun openProfile(uid: Long, name: String?) {
        if ((backStack.last() as? Route.Profile)?.uid != uid) push(Route.Profile(uid, name))
    }

    /** 打开一个通知列表，正开着这个列表时不再叠一层 */
    fun openNotices(tab: NoticeTab) {
        if ((backStack.last() as? Route.Notices)?.tab != tab) push(Route.Notices(tab))
    }

    /** 关掉压着的页面，回到主页面的 tab 那一格 */
    fun showTab(tab: Tab) {
        while (backStack.size > 1) backStack.removeAt(backStack.lastIndex)
        this.tab = tab
    }

    /** 打开和这个人的私信，正开着和这个人的对话时不再叠一层 */
    fun openChat(uid: Long, name: String?) {
        if ((backStack.last() as? Route.Chat)?.uid != uid) push(Route.Chat(uid, name))
    }

    /** 打开登录页，参数见 [Route.Login]；正开着登录页时不再叠一层 */
    fun openLogin(uid: Long? = null, note: String? = null) {
        if (backStack.last() !is Route.Login) push(Route.Login(uid, note))
    }

    fun openLottery(draw: LotteryDraw) {
        push(Route.Lottery(draw.postId, draw.revealTime, draw.count, draw.start, draw.removeDuplicated))
    }

    private fun postRoute(target: PostTarget) = Route.Post(target.postId, target.title, target.floor, target.commentCount, System.nanoTime())
}
