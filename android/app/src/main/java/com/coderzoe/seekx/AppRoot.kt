package com.coderzoe.seekx

import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSerializable
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.viewmodel.navigation3.rememberViewModelStoreNavEntryDecorator
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberDecoratedNavEntries
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.runtime.serialization.NavBackStackSerializer
import androidx.navigation3.scene.NavigationBackHandler
import androidx.navigation3.scene.Scene
import androidx.navigation3.scene.SinglePaneSceneStrategy
import androidx.navigation3.scene.rememberNavigationEventState
import androidx.navigation3.scene.rememberSceneState
import androidx.navigation3.ui.NavDisplay
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.SessionState
import com.coderzoe.seekx.feature.account.AboutNodeSeekScreen
import com.coderzoe.seekx.feature.account.AboutScreen
import com.coderzoe.seekx.feature.account.CloudflareScreen
import com.coderzoe.seekx.feature.account.NetworkScreen
import com.coderzoe.seekx.feature.account.ProxyServerScreen
import com.coderzoe.seekx.feature.account.SiteCheckScreen
import com.coderzoe.seekx.feature.account.AccountSecurityScreen
import com.coderzoe.seekx.feature.account.AppUpdates
import com.coderzoe.seekx.feature.account.AppVersion
import com.coderzoe.seekx.feature.account.ChangePasswordScreen
import com.coderzoe.seekx.feature.account.CheckInScreen
import com.coderzoe.seekx.feature.account.CoinRecordsScreen
import com.coderzoe.seekx.feature.account.EditProfileScreen
import com.coderzoe.seekx.feature.account.EmailScreen
import com.coderzoe.seekx.feature.account.GeneralSettingsScreen
import com.coderzoe.seekx.feature.account.FriendsScreen
import com.coderzoe.seekx.feature.account.HistoryScreen
import com.coderzoe.seekx.feature.account.InviteScreen
import com.coderzoe.seekx.feature.account.LicenseScreen
import com.coderzoe.seekx.feature.account.LicensesScreen
import com.coderzoe.seekx.feature.account.LoginScreen
import com.coderzoe.seekx.feature.account.PrivacyScreen
import com.coderzoe.seekx.feature.account.ProvidersScreen
import com.coderzoe.seekx.feature.account.QuickTool
import com.coderzoe.seekx.feature.account.QuickToolsScreen
import com.coderzoe.seekx.feature.home.AwardScreen
import com.coderzoe.seekx.feature.account.RulingsScreen
import com.coderzoe.seekx.feature.account.SignInHistoryScreen
import com.coderzoe.seekx.feature.account.StardustRecordsScreen
import com.coderzoe.seekx.feature.account.TelegramScreen
import com.coderzoe.seekx.feature.account.TwoFactorScreen
import com.coderzoe.seekx.feature.account.UpdatePrompt
import com.coderzoe.seekx.feature.account.VerificationHost
import com.coderzoe.seekx.feature.imagehost.ImageHostScreen
import com.coderzoe.seekx.feature.lottery.LotteryMakerScreen
import com.coderzoe.seekx.feature.lottery.LotteryScreen
import com.coderzoe.seekx.feature.messages.ChatScreen
import com.coderzoe.seekx.feature.messages.NoticeScreen
import com.coderzoe.seekx.feature.messages.NotificationSettingsScreen
import com.coderzoe.seekx.feature.messages.NotificationTarget
import com.coderzoe.seekx.feature.newpost.NewPostScreen
import com.coderzoe.seekx.feature.post.PostScreen
import com.coderzoe.seekx.feature.profile.BlockSearchScreen
import com.coderzoe.seekx.feature.profile.BlocksScreen
import com.coderzoe.seekx.feature.profile.CollectionsScreen
import com.coderzoe.seekx.feature.profile.FollowListScreen
import com.coderzoe.seekx.feature.profile.MemberSearchScreen
import com.coderzoe.seekx.feature.profile.ProfileScreen
import com.coderzoe.seekx.feature.profile.UserCard
import com.coderzoe.seekx.ui.LocalAppToasts
import com.coderzoe.seekx.ui.PAGE_TRANSITION_MS
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.rememberToastState
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.SharedFlow

/** 压上一页时下面那页往左挪自己宽度的几分之一 */
private const val BEHIND_PAGE_SHIFT = 4

/** app 的页面：底部标签所在的主页面和压在上面的各页，用户卡片、人机验证和"新版本已下载好"的提示盖在最上面；app 显示期间定时查未读数；点了系统通知时打开它要去的页面（notificationTaps）；登录刚失效时在当前页面提示一次 */
@Composable
fun AppRoot(forum: Forum, updates: AppUpdates, notificationTaps: Flow<NotificationTarget>) {
    val backStack = rememberSerializable(serializer = NavBackStackSerializer(Route.serializer())) {
        NavBackStack<Route>(Route.Main)
    }
    val card = rememberSaveable(stateSaver = CardTarget.Saver) { mutableStateOf<CardTarget?>(null) }
    val tab = rememberSaveable { mutableStateOf(Tab.Home) }
    val nav = remember(backStack, card, tab) { Navigator(backStack, card, tab) }

    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) { forum.unread.watch() }
    }
    LaunchedEffect(nav, notificationTaps) { notificationTaps.collect(nav::open) }

    Pages(
        backStack = backStack,
        appToasts = rememberAppToasts(forum.login.expired),
        entryProvider = entryProvider {
            entry<Route.Main> {
                MainTabs(forum, nav)
            }
            entry<Route.Notices> { route ->
                NoticeScreen(
                    forum = forum,
                    tab = route.tab,
                    onBack = { nav.close(route) },
                    onOpenPost = nav::openPost,
                    onOpenLottery = nav::openLottery,
                    onOpenChat = nav::openChat,
                    onOpenUser = nav::openUser,
                )
            }
            entry<Route.Chat> { route ->
                ChatScreen(
                    forum = forum,
                    uid = route.uid,
                    name = route.name,
                    onBack = { nav.close(route) },
                    onOpenPost = nav::openPost,
                    onOpenLottery = nav::openLottery,
                    onOpenChat = nav::openChat,
                    onOpenProfile = nav::openProfile,
                    onLogin = { nav.openLogin(forum.login.session.value.account?.uid) },
                )
            }
            entry<Route.Profile> { route ->
                ProfileScreen(
                    forum = forum,
                    uid = route.uid,
                    name = route.name,
                    onBack = { nav.close(route) },
                    onOpenPost = nav::openPost,
                    onOpenLottery = nav::openLottery,
                    onOpenProfile = nav::openProfile,
                    onMessage = nav::openChat,
                    onOpenFollows = { tab -> nav.push(Route.Follows(tab)) },
                    onOpenCoins = { nav.push(Route.CoinRecords) },
                    onOpenStardust = { nav.push(Route.StardustRecords) },
                    onEditProfile = { nav.push(Route.EditProfile) },
                )
            }
            entry<Route.Follows> { route ->
                FollowListScreen(forum, route.tab, onBack = { nav.close(route) }, onOpenProfile = nav::openProfile)
            }
            entry<Route.FindMembers> { route ->
                MemberSearchScreen(forum, onBack = { nav.close(route) }, onOpenProfile = nav::openProfile)
            }
            entry<Route.Collections> { route ->
                CollectionsScreen(forum, onBack = { nav.close(route) }, onOpenPost = nav::openPost)
            }
            entry<Route.CoinRecords> { route ->
                CoinRecordsScreen(forum, onBack = { nav.close(route) })
            }
            entry<Route.StardustRecords> { route ->
                StardustRecordsScreen(forum, onBack = { nav.close(route) }, onOpenUser = nav::openUser)
            }
            entry<Route.History> { route ->
                HistoryScreen(forum, onBack = { nav.close(route) }, onOpenPost = nav::openPost)
            }
            entry<Route.Invite> { route ->
                InviteScreen(forum, onBack = { nav.close(route) })
            }
            entry<Route.Blocks> { route ->
                BlocksScreen(
                    forum = forum,
                    onBack = { nav.close(route) },
                    onAdd = { nav.push(Route.BlockSearch) },
                    onOpenProfile = nav::openProfile,
                    onOpenPost = nav::openPost,
                )
            }
            entry<Route.CheckIn> { route ->
                CheckInScreen(forum, route.focus, onBack = { nav.close(route) }, onOpenProfile = nav::openProfile)
            }
            entry<Route.EditProfile> { route ->
                EditProfileScreen(forum, onBack = { nav.close(route) })
            }
            entry<Route.QuickTools> { route ->
                QuickToolsScreen(forum, onBack = { nav.close(route) }, onOpen = nav::open)
            }
            entry<Route.Award> { route ->
                AwardScreen(forum, nav::openPost, remember { ToastState() }, onBack = { nav.close(route) })
            }
            entry<Route.Rulings> { route ->
                RulingsScreen(forum, onBack = { nav.close(route) }, onOpenUser = nav::openUser, onOpenPost = nav::openPost)
            }
            entry<Route.LotteryMaker> { route ->
                LotteryMakerScreen(onBack = { nav.close(route) })
            }
            entry<Route.Providers> { route ->
                ProvidersScreen(forum, onBack = { nav.close(route) }, onOpenProfile = nav::openProfile, onOpenPost = nav::openPost)
            }
            entry<Route.Friends> { route ->
                FriendsScreen(forum, onBack = { nav.close(route) }, onOpenProfile = nav::openProfile, onOpenPost = nav::openPost)
            }
            entry<Route.ImageHost> { route ->
                ImageHostScreen(forum, onBack = { nav.close(route) })
            }
            entry<Route.GeneralSettings> { route ->
                GeneralSettingsScreen(forum, route.focus, onBack = { nav.close(route) })
            }
            entry<Route.Network> { route ->
                NetworkScreen(
                    forum,
                    route.focus,
                    onBack = { nav.close(route) },
                    onOpenCloudflare = { nav.push(Route.CloudflareAddress) },
                    onOpenProxy = { nav.push(Route.ProxyServer) },
                    onOpenSite = { site -> nav.push(Route.SiteCheck(site)) },
                )
            }
            entry<Route.CloudflareAddress> { route ->
                CloudflareScreen(forum, onBack = { nav.close(route) })
            }
            entry<Route.ProxyServer> { route ->
                ProxyServerScreen(forum, onBack = { nav.close(route) })
            }
            entry<Route.SiteCheck> { route ->
                SiteCheckScreen(forum, route.site, onBack = { nav.close(route) })
            }
            entry<Route.NotificationSettings> { route ->
                NotificationSettingsScreen(forum, route.focus, onBack = { nav.close(route) }, onOpenTelegram = { nav.push(Route.Telegram) })
            }
            entry<Route.AccountSecurity> { route ->
                AccountSecurityScreen(
                    forum,
                    onBack = { nav.close(route) },
                    onOpenPassword = { nav.push(Route.ChangePassword) },
                    onOpenTwoFactor = { nav.push(Route.TwoFactor) },
                    onOpenEmail = { nav.push(Route.Email) },
                    onOpenTelegram = { nav.push(Route.Telegram) },
                    onOpenSignIns = { nav.push(Route.SignInHistory) },
                )
            }
            entry<Route.Email> { route ->
                EmailScreen(forum, onBack = { nav.close(route) })
            }
            entry<Route.Telegram> { route ->
                TelegramScreen(forum, onBack = { nav.close(route) })
            }
            entry<Route.SignInHistory> { route ->
                SignInHistoryScreen(forum, onBack = { nav.close(route) })
            }
            entry<Route.About> { route ->
                AboutScreen(
                    forum,
                    updates,
                    AppVersion(BuildConfig.VERSION_NAME, BuildConfig.VERSION_CODE),
                    route.focus,
                    onBack = { nav.close(route) },
                    onOpenChat = nav::openChat,
                    onOpenNodeSeek = { nav.push(Route.AboutNodeSeek) },
                    onOpenPrivacy = { nav.push(Route.Privacy) },
                    onOpenLicenses = { nav.push(Route.Licenses) },
                )
            }
            entry<Route.AboutNodeSeek> { route ->
                AboutNodeSeekScreen(onBack = { nav.close(route) }, onOpenPost = nav::openPost)
            }
            entry<Route.Privacy> { route ->
                PrivacyScreen(onBack = { nav.close(route) })
            }
            entry<Route.Licenses> { route ->
                LicensesScreen(onBack = { nav.close(route) }, onOpen = { nav.push(Route.License(it)) })
            }
            entry<Route.License> { route ->
                LicenseScreen(route.name, onBack = { nav.close(route) })
            }
            entry<Route.ChangePassword> { route ->
                ChangePasswordScreen(forum, onBack = { nav.close(route) })
            }
            entry<Route.TwoFactor> { route ->
                TwoFactorScreen(forum, onBack = { nav.close(route) })
            }
            entry<Route.BlockSearch> { route ->
                BlockSearchScreen(forum, onBack = { nav.close(route) }, onOpenProfile = nav::openProfile)
            }
            entry<Route.Login> { route ->
                LoginScreen(forum, route.uid, route.note, onClose = { nav.close(route) })
            }
            entry<Route.Post> { route ->
                PostScreen(
                    forum = forum,
                    post = route.target,
                    onBack = { nav.close(route) },
                    onOpenPost = nav::openPost,
                    onOpenChat = nav::openChat,
                    onOpenUser = nav::openUser,
                    onOpenLottery = nav::openLottery,
                )
            }
            entry<Route.NewPost>(metadata = riseTransitions()) { route ->
                NewPostScreen(
                    forum = forum,
                    category = route.category,
                    onClose = { nav.close(route) },
                    onPublished = { post -> nav.replaceWithPost(route, post) },
                )
            }
            entry<Route.Lottery> { route ->
                LotteryScreen(forum, route.draw, onBack = { nav.close(route) }, onOpenPost = nav::openPost)
            }
        },
    )

    nav.card?.let { target ->
        UserCard(
            forum = forum,
            uid = target.uid,
            name = target.name,
            anchor = target.anchor,
            onDismiss = nav::closeCard,
            onOpenProfile = { uid, name ->
                nav.closeCard()
                nav.openProfile(uid, name)
            },
            onMessage = { uid, name ->
                nav.closeCard()
                nav.openChat(uid, name)
            },
        )
    }

    VerificationHost(forum.verification)
    UpdatePrompt(updates)
}

/** 不属于哪一页的提示：登录着的账号刚失效时提示一次，由当前显示的页面显示在它自己的提示位置上 */
@Composable
private fun rememberAppToasts(expired: SharedFlow<Unit>): ToastState {
    val toasts = rememberToastState()
    LaunchedEffect(expired) { expired.collect { toasts.show(Toast.hint(SessionState.Expired.MESSAGE)) } }
    return toasts
}

/** 系统通知点开后去哪一页 */
private fun Navigator.open(target: NotificationTarget) = when (target) {
    is NotificationTarget.Notices -> openNotices(target.tab)
    is NotificationTarget.Chat -> openChat(target.uid, target.name)
    NotificationTarget.Messages -> showTab(Tab.Messages)
}

/** 快捷功能里的一项打开哪一页 */
internal fun Navigator.open(tool: QuickTool) = when (tool) {
    QuickTool.Award -> push(Route.Award)
    QuickTool.Rulings -> push(Route.Rulings)
    QuickTool.Lottery -> push(Route.LotteryMaker)
    QuickTool.Invite -> push(Route.Invite)
    QuickTool.Providers -> push(Route.Providers)
    QuickTool.Friends -> push(Route.Friends)
    QuickTool.ImageHost -> push(Route.ImageHost)
}

/** 压在一起的页面：返回手势松手后才回到上一页，播放和点返回按钮一样的动画，拖动时页面不动 */
@Composable
private fun Pages(backStack: NavBackStack<Route>, appToasts: ToastState, entryProvider: (Route) -> NavEntry<Route>) {
    val entries = rememberDecoratedNavEntries(
        backStack = backStack,
        entryDecorators = listOf(
            rememberSaveableStateHolderNavEntryDecorator(),
            rememberViewModelStoreNavEntryDecorator(),
        ),
        entryProvider = entryProvider,
    )
    val pop: () -> Unit = { backStack.removeLastOrNull() }
    val sceneState = rememberSceneState(entries, sceneStrategies = listOf(SinglePaneSceneStrategy()), onBack = pop)
    NavigationBackHandler(sceneState, rememberNavigationEventState(sceneState), onBackCompleted = pop)
    CompositionLocalProvider(LocalAppToasts provides appToasts) {
        NavDisplay(
            sceneState = sceneState,
            navigationEventState = rememberNavigationEventState(sceneState),
            transitionSpec = { pushTransition() },
            popTransitionSpec = { popTransition() },
        )
    }
}

private fun AnimatedContentTransitionScope<Scene<Route>>.pushTransition(): ContentTransform =
    slideInHorizontally(pageSlide()) { it } togetherWith slideOutHorizontally(pageSlide()) { -it / BEHIND_PAGE_SHIFT }

private fun AnimatedContentTransitionScope<Scene<Route>>.popTransition(): ContentTransform =
    slideInHorizontally(pageSlide()) { -it / BEHIND_PAGE_SHIFT } togetherWith slideOutHorizontally(pageSlide()) { it }

private fun <T> pageSlide() = tween<T>(PAGE_TRANSITION_MS, easing = FastOutSlowInEasing)

/** 从底部升起、盖满整屏的页面（发帖页）：压上来时从底下升起，下面的页面不动；离开时落回底下 */
private fun riseTransitions(): Map<String, Any> =
    NavDisplay.transitionSpec { slideInVertically(pageSlide()) { it } togetherWith ExitTransition.KeepUntilTransitionsFinished } +
        NavDisplay.popTransitionSpec { EnterTransition.None togetherWith slideOutVertically(pageSlide()) { it } }
