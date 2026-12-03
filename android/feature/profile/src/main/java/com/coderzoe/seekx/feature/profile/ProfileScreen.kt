package com.coderzoe.seekx.feature.profile

import android.content.Context
import androidx.activity.compose.LocalActivity
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.PrimaryScrollableTabRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.LotteryDraw
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.SessionState
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.ImageViewer
import com.coderzoe.seekx.ui.MoreMenu
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.PopupMenuItem
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.SelectableArea
import com.coderzoe.seekx.ui.SelectionStart
import com.coderzoe.seekx.ui.TOP_BAR_HEIGHT
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.contentOnDark
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.rememberCopyText
import com.coderzoe.seekx.ui.rememberLinkContext
import com.coderzoe.seekx.ui.shareLink
import com.coderzoe.seekx.ui.unselected
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.launch

/** 收起后顶栏中间的小头像 */
private val BAR_AVATAR = 26.dp

/** 标签栏盖住头部底边的高度，圆角露出下面的底色 */
private val SHEET_OVERLAP = 16.dp
private val SHEET_SHAPE = RoundedCornerShape(topStart = SHEET_OVERLAP, topEnd = SHEET_OVERLAP)
private val TAB_HEIGHT = 48.dp
private val TAB_PADDING = 16.dp

/** 标签的字换成选中时颜色渐变过去的弹簧，照组件库标签栏（[PrimaryScrollableTabRow]）的默认值 */
private val TAB_SELECT = spring<Color>(stiffness = 1600f)

/** 标签的字换成没选中时颜色渐变过去的弹簧，比选中时快，同样照组件库 */
private val TAB_DESELECT = spring<Color>(stiffness = 3800f)

/** 顶栏的小头像和名字在头部收起过半后才出现 */
private const val TITLE_FROM = 0.5f

private enum class ProfileTab { Readme, Posts, Comments }

/** 用户主页：顶部是头像取色的渐变底，放头像、名字、简介、数字和关注、私信按钮，下面是说明、主题帖、评论三个标签，往上滑时头部收进顶栏 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProfileScreen(
    forum: Forum,
    uid: Long,
    name: String?,
    onBack: () -> Unit,
    onOpenPost: (PostTarget) -> Unit,
    onOpenLottery: (LotteryDraw) -> Unit,
    onOpenProfile: (uid: Long, name: String?) -> Unit,
    onMessage: (uid: Long, name: String?) -> Unit,
    onOpenFollows: (FollowTab) -> Unit,
    onOpenCoins: () -> Unit,
    onOpenStardust: () -> Unit,
    onEditProfile: () -> Unit,
) {
    val vm: ProfileViewModel = viewModel {
        ProfileViewModel(forum.members, forum.blocks, forum.wallet, uid, name, forum.myProfile.changes.filter { forum.login.session.value.isMe(uid) })
    }
    val state = vm.member
    val member = state.member
    val shownName = member?.name ?: name
    val tone = rememberAvatarTone(uid)
    val headerColors = MaterialTheme.colorScheme.profileHeaderColors(tone).map { animateColorAsState(it, label = "header").value }
    val density = LocalDensity.current
    val collapsedTop = WindowInsets.safeDrawing.getTop(density) + with(density) { TOP_BAR_HEIGHT.roundToPx() }
    val collapse = rememberCollapseState()
    var viewedImage by rememberSaveable { mutableStateOf<String?>(null) }
    var confirmingBlock by rememberSaveable { mutableStateOf(false) }
    val session by forum.login.session.collectAsStateWithLifecycle()
    val blocking = vm.blocking
    val marked by forum.history.marked.collectAsStateWithLifecycle()
    val context = rememberLinkContext(onOpenPost, { onMessage(it, null) }, { viewedImage = it }, vm.toasts::show, onOpenProfile = onOpenProfile, onOpenLottery = onOpenLottery)
    val tabs = ProfileTab.entries

    val copy = rememberCopyText(vm.toasts::show)
    val actionsShown = session is SessionState.LoggedIn && !session.isMe(uid)

    LightStatusBarIcons()

    Box(Modifier.fillMaxSize().background(headerColors.last())) {
        // 下拉时头图往下挪，露出来的那块铺成头图最上面的颜色，和头图接得上
        RefreshBox(
            refreshing = vm.refreshing,
            onRefresh = vm::refresh,
            modifier = Modifier.background(headerColors.first()),
            indicatorTop = with(density) { collapsedTop.toDp() },
            color = MaterialTheme.colorScheme.contentOnDark,
        ) {
            CollapsingLayout(
                state = collapse,
                collapsedTop = collapsedTop,
                overlap = with(density) { SHEET_OVERLAP.roundToPx() },
                header = {
                    ProfileHeader(
                        info = HeaderInfo(uid, name, state.lookup, actionsShown, state.following, blocking.stateOf(uid) == Blocked.Yes),
                        colors = headerColors,
                        topSpace = with(density) { collapsedTop.toDp() },
                        bottomSpace = SHEET_OVERLAP,
                        visibleTop = { collapsedTop - collapse.offset },
                        onFollow = state::toggleFollow,
                        onMessage = { onMessage(uid, shownName) },
                        onCopy = copy,
                        onRetry = state::load,
                        own = OwnPages(onOpenFollows, onOpenCoins, onOpenStardust).takeIf { session.isMe(uid) },
                    )
                },
                sheet = {
                    Sheet(tabs, member?.posts, member?.comments) { tab ->
                        when (tab) {
                            ProfileTab.Posts -> PostList(vm.posts, "还没有主题帖", marked, SHEET_SIDE) { onOpenPost(PostTarget(it.postId, it.title)) }
                            ProfileTab.Comments -> CommentList(vm.comments, onOpenPost)
                            ProfileTab.Readme -> SelectableArea(SelectionStart.Word, vm.toasts) { ReadmeView(state.lookup, context) }
                        }
                    }
                },
            )
        }
        ProfileBar(
            uid = uid,
            name = nameOrUid(shownName, uid),
            fraction = collapse.fraction,
            color = headerColors.last(),
            onBack = onBack,
        ) {
            if (session.isMe(uid)) {
                OwnActions(uid, onEditProfile)
            } else {
                MoreMenu { close ->
                    if (actionsShown) {
                        val blocked = blocking.stateOf(uid) == Blocked.Yes
                        PopupMenuItem("转账", icon = painterResource(UiR.drawable.ic_stardust), onClick = { close(); vm.openTransfer() })
                        ShareItem(uid, close)
                        PopupMenuItem(
                            text = if (blocked) "解除屏蔽" else "屏蔽",
                            icon = painterResource(UiR.drawable.ic_block),
                            destructive = !blocked,
                            enabled = blocking.canChange(uid, shownName) && !blocking.changing(uid),
                            onClick = { close(); confirmingBlock = true },
                        )
                    } else {
                        ShareItem(uid, close)
                    }
                }
            }
        }
        ToastHost(vm.toasts, Modifier.align(Alignment.BottomCenter))
        vm.transfer?.let { TransferPanel(it, nameOrUid(shownName, uid), onDismiss = vm::closeTransfer) }
    }

    viewedImage?.let { ImageViewer(it) { viewedImage = null } }
    if (confirmingBlock) BlockConfirm(blocking, uid, shownName) { confirmingBlock = false }
}

/** 圆角的标签栏和下面左右滑动的列表 */
@Composable
private fun Sheet(tabs: List<ProfileTab>, posts: Int?, comments: Int?, page: @Composable (ProfileTab) -> Unit) {
    val pager = rememberPagerState { tabs.size }
    val scope = rememberCoroutineScope()
    Column(Modifier.fillMaxSize().clip(SHEET_SHAPE).background(MaterialTheme.colorScheme.surface)) {
        PrimaryScrollableTabRow(
            selectedTabIndex = pager.currentPage.coerceAtMost(tabs.lastIndex),
            edgePadding = 8.dp,
            containerColor = Color.Transparent,
            divider = {},
        ) {
            tabs.forEachIndexed { index, tab ->
                SheetTab(tabLabel(tab, posts, comments), selected = index == pager.currentPage) { scope.launch { pager.animateScrollToPage(index) } }
            }
        }
        HorizontalPager(pager, Modifier.weight(1f).fillMaxWidth(), key = { tabs[it] }) { index -> page(tabs[index]) }
    }
}

/** 标签栏上的一个标签，样子照组件库的标签，按下效果用 app 自己的 */
@Composable
private fun SheetTab(text: String, selected: Boolean, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val color by animateColorAsState(if (selected) scheme.onSurface else scheme.unselected, if (selected) TAB_SELECT else TAB_DESELECT, label = "tab")
    Box(
        Modifier.selectable(selected = selected, role = Role.Tab, onClick = onClick).height(TAB_HEIGHT).padding(horizontal = TAB_PADDING),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            style = MaterialTheme.typography.titleSmall,
            color = color,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
            maxLines = 1,
        )
    }
}

private fun tabLabel(tab: ProfileTab, posts: Int?, comments: Int?): String = when (tab) {
    ProfileTab.Posts -> listOfNotNull("主题帖", posts?.toString()).joinToString(" ")
    ProfileTab.Comments -> listOfNotNull("评论", comments?.toString()).joinToString(" ")
    ProfileTab.Readme -> "说明"
}

/** 交给系统分享这个人主页的网址 */
private fun Context.shareProfile(uid: Long) = shareLink(NodeSeek.memberShareUrl(uid))

/** 别人主页"更多"菜单里的分享 */
@Composable
private fun ShareItem(uid: Long, close: () -> Unit) {
    val context = LocalContext.current
    PopupMenuItem("分享", icon = rememberVectorPainter(Icons.Outlined.Share), onClick = { close(); context.shareProfile(uid) })
}

/** 自己主页顶栏右边：编辑资料、分享两个图标 */
@Composable
private fun OwnActions(uid: Long, onEditProfile: () -> Unit) {
    val context = LocalContext.current
    PlainIconButton(onClick = onEditProfile) { Icon(painterResource(R.drawable.ic_bar_edit), contentDescription = "编辑资料") }
    PlainIconButton(onClick = { context.shareProfile(uid) }) { Icon(painterResource(R.drawable.ic_bar_share), contentDescription = "分享") }
}

/** 顶栏：返回、收起后出现的小头像和名字、右边的 actions（自己的主页是编辑资料和分享，别人的是"更多"菜单），头部收起时底色渐渐变实 */
@Composable
private fun ProfileBar(
    uid: Long,
    name: String,
    fraction: Float,
    color: Color,
    onBack: () -> Unit,
    actions: @Composable RowScope.() -> Unit,
) {
    val onHeader = MaterialTheme.colorScheme.onProfileHeader
    TopBar(
        title = {
            Row(Modifier.alpha(((fraction - TITLE_FROM) / (1f - TITLE_FROM)).coerceIn(0f, 1f)), verticalAlignment = Alignment.CenterVertically) {
                Avatar(uid, BAR_AVATAR)
                Spacer(Modifier.width(8.dp))
                Text(name, color = onHeader, style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        },
        navigation = { CompositionLocalProvider(LocalContentColor provides onHeader) { BackButton(onBack) } },
        actions = { CompositionLocalProvider(LocalContentColor provides onHeader) { actions() } },
        color = color.copy(alpha = fraction),
    )
}

/** 顶部是深色底，停留在这一页时状态栏用白色图标；离开时换回当前深浅色该用的图标，停留时深浅色变了也照样是白色 */
@Composable
private fun LightStatusBarIcons() {
    val window = LocalActivity.current?.window ?: return
    val view = LocalView.current
    val dark = isSystemInDarkTheme()
    DisposableEffect(window, view, dark) {
        val controller = WindowCompat.getInsetsController(window, view)
        controller.isAppearanceLightStatusBars = false
        onDispose { controller.isAppearanceLightStatusBars = !dark }
    }
}
