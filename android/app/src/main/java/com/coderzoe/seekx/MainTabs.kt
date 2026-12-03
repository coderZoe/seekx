package com.coderzoe.seekx

import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.SecondTab
import com.coderzoe.seekx.data.SessionState
import com.coderzoe.seekx.feature.account.AccountEntry
import com.coderzoe.seekx.feature.account.AccountScreen
import com.coderzoe.seekx.feature.home.AwardScreen
import com.coderzoe.seekx.feature.home.HomeScreen
import com.coderzoe.seekx.feature.messages.MessagesScreen
import com.coderzoe.seekx.ui.ButtonPress
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.WithUnreadBadge
import com.coderzoe.seekx.ui.unreadBadgeOverhang
import com.coderzoe.seekx.ui.unselected
import kotlinx.coroutines.flow.MutableSharedFlow

/** 设置里选的首页右边那一格 */
private val SecondTab.tab: Tab
    get() = when (this) {
        SecondTab.Award -> Tab.Award
        SecondTab.Mail -> Tab.Mail
    }

/** 换标签时新旧两页交叠淡入淡出的时长 */
private const val TAB_FADE_MS = 200

/** 主页面：底部栏和标签切换，每个标签保留自己的滚动位置；首页右边那一格按设置放推荐阅读或邮箱；底部栏中间一直是发帖按钮，打开时先选好首页正在看的分区，没登录时提示先登录 */
@Composable
internal fun MainTabs(forum: Forum, nav: Navigator) {
    val vm = viewModel { MainTabsViewModel() }
    val toasts = vm.toasts
    val tab = nav.tab
    val unread by forum.inboxUnread.count.collectAsStateWithLifecycle()
    val second by forum.settings.secondTab.collectAsStateWithLifecycle()
    val tabStates = rememberSaveableStateHolder()

    /** 再点正在看的那一格时发出，首页和推荐阅读的列表回到顶部并刷新 */
    val reselected = remember { Tab.entries.associateWith { MutableSharedFlow<Unit>(extraBufferCapacity = 1) } }

    val bottomBar: @Composable (category: String?) -> Unit = { category ->
        BottomBar(
            current = tab,
            second = second.tab,
            unread = unread,
            onSelect = { selected -> if (selected != tab) nav.tab = selected else reselected.getValue(selected).tryEmit(Unit) },
            onCompose = { vm.compose(forum.login.session.value) { if (nav.atMain) nav.push(Route.NewPost(category)) } },
        )
    }

    // 按返回先回首页并提示"再按一次退出"，在首页、提示还显示着时不接，交给系统离开 app；写在标签内容前面，标签自己的返回先处理
    BackHandler(enabled = nav.atMain && !(tab == Tab.Home && vm.exitPrompted)) {
        nav.tab = Tab.Home
        vm.promptExit()
    }
    Crossfade(targetState = tab, animationSpec = tween(TAB_FADE_MS), label = "tab") { shown ->
        tabStates.SaveableStateProvider(shown.name) {
            when (shown) {
                Tab.Home -> HomeScreen(forum, nav::openPost, nav::openProfile, toasts, bottomBar, reselected.getValue(Tab.Home))
                Tab.Award -> AwardScreen(forum, nav::openPost, toasts, bottomBar = { bottomBar(null) }, refreshes = reselected.getValue(Tab.Award))
                Tab.Mail -> Placeholder("邮箱之后做", toasts) { bottomBar(null) }
                Tab.Messages -> MessagesScreen(
                    forum = forum,
                    onLogin = { nav.openLogin(forum.login.session.value.account?.uid) },
                    onOpenNotices = { notices -> nav.push(Route.Notices(notices)) },
                    onOpenChat = nav::openChat,
                    onFindMembers = { nav.push(Route.FindMembers) },
                    toasts = toasts,
                    bottomBar = { bottomBar(null) },
                )
                Tab.Account -> AccountScreen(forum, nav::open, toasts) { bottomBar(null) }
            }
        }
    }
}

/** "我"页的入口和设置搜索打开哪一页 */
private fun Navigator.open(entry: AccountEntry) = when (entry) {
    is AccountEntry.Login -> openLogin(entry.uid, entry.note)
    is AccountEntry.Profile -> openProfile(entry.uid, entry.name)
    AccountEntry.Collections -> push(Route.Collections)
    AccountEntry.History -> push(Route.History)
    AccountEntry.Blocks -> push(Route.Blocks)
    is AccountEntry.CheckIn -> push(Route.CheckIn(entry.focus))
    AccountEntry.QuickTools -> push(Route.QuickTools)
    is AccountEntry.Tool -> open(entry.tool)
    is AccountEntry.GeneralSettings -> push(Route.GeneralSettings(entry.focus))
    is AccountEntry.Network -> push(Route.Network(entry.focus))
    AccountEntry.CloudflareAddress -> push(Route.CloudflareAddress)
    AccountEntry.ProxyServer -> push(Route.ProxyServer)
    is AccountEntry.Notifications -> push(Route.NotificationSettings(entry.focus))
    AccountEntry.Security -> push(Route.AccountSecurity)
    AccountEntry.ChangePassword -> push(Route.ChangePassword)
    AccountEntry.TwoFactor -> push(Route.TwoFactor)
    AccountEntry.Email -> push(Route.Email)
    AccountEntry.Telegram -> push(Route.Telegram)
    AccountEntry.SignInHistory -> push(Route.SignInHistory)
    is AccountEntry.About -> push(Route.About(entry.focus))
    AccountEntry.AboutNodeSeek -> push(Route.AboutNodeSeek)
    AccountEntry.Privacy -> push(Route.Privacy)
    AccountEntry.Licenses -> push(Route.Licenses)
    AccountEntry.EditProfile -> push(Route.EditProfile)
    AccountEntry.CoinRecords -> push(Route.CoinRecords)
    AccountEntry.StardustRecords -> push(Route.StardustRecords)
}

/** 底部几个标签共用的提示，"再按一次退出"也在这里 */
internal class MainTabsViewModel : ViewModel() {
    val toasts = ToastState()
    private var exitPrompt by mutableStateOf<Toast?>(null)

    /** "再按一次退出"还显示着 */
    val exitPrompted: Boolean get() = exitPrompt?.let(toasts::isShowing) == true

    fun promptExit() {
        exitPrompt = Toast.hint("再按一次退出").also(toasts::show)
    }

    /** 点了发帖：登录着就 open，登录已失效或没登录时提示 */
    fun compose(session: SessionState, open: () -> Unit) = when (session) {
        is SessionState.LoggedIn -> open()
        is SessionState.Expired -> toasts.show(Toast.hint(SessionState.Expired.MESSAGE))
        SessionState.LoggedOut -> toasts.show(Toast.hint("登录后才能发帖"))
    }
}

/** 底部栏最矮的高度 */
private val BAR_HEIGHT = 52.dp

/** 底部栏，second 是首页右边那一格，unread 是"消息"角标上的数；中间的发帖按钮登没登录都在，样子不变 */
@Composable
private fun BottomBar(current: Tab, second: Tab, unread: Int, onSelect: (Tab) -> Unit, onCompose: () -> Unit) {
    Surface {
        Row(Modifier.navigationBarsPadding().fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            TabItem(Tab.Home, current, onSelect)
            TabItem(second, current, onSelect)
            ComposeButton(onCompose)
            TabItem(Tab.Messages, current, onSelect, unread = unread)
            TabItem(Tab.Account, current, onSelect)
        }
    }
}

@Composable
private fun RowScope.TabItem(tab: Tab, current: Tab, onSelect: (Tab) -> Unit, unread: Int = 0) {
    val selected = tab == current
    // 上下留出角标伸出去的高度，字放大时底部栏跟着长高，角标不会被切掉
    Box(
        Modifier.weight(1f)
            .heightIn(min = BAR_HEIGHT)
            .clickable(interactionSource = null, indication = null) { onSelect(tab) }
            .padding(vertical = unreadBadgeOverhang()),
        contentAlignment = Alignment.Center,
    ) {
        WithUnreadBadge(unread) {
            Text(
                text = tab.label,
                style = MaterialTheme.typography.titleLarge,
                fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
                color = if (selected) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.unselected,
            )
        }
    }
}

@Composable
private fun RowScope.ComposeButton(onClick: () -> Unit) {
    Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
        Box(
            Modifier.size(width = 52.dp, height = 36.dp)
                .clip(RoundedCornerShape(10.dp))
                .clickable(interactionSource = null, indication = ButtonPress, role = Role.Button, onClick = onClick)
                .background(MaterialTheme.colorScheme.primary),
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Filled.Add, contentDescription = "发帖", tint = MaterialTheme.colorScheme.onPrimary)
        }
    }
}

@Composable
private fun Placeholder(text: String, toasts: ToastState, bottomBar: @Composable () -> Unit) {
    Scaffold(bottomBar = bottomBar, snackbarHost = { ToastHost(toasts) }) { padding ->
        Box(Modifier.padding(padding).fillMaxSize(), contentAlignment = Alignment.Center) {
            Text(text, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}
