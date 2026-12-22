package com.coderzoe.seekx.feature.profile

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.SiteUser
import com.coderzoe.seekx.data.BlockList
import com.coderzoe.seekx.data.BlockedPost
import com.coderzoe.seekx.data.BlockedPosts
import com.coderzoe.seekx.data.Blocks
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.SessionState
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.AvatarBone
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.GroupRow
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.PostBrief
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.Segmented
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.dayTitle
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.localDay
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.pageWidth
import kotlinx.coroutines.CoroutineScope

private val ROW_PADDING = 16.dp

/** 行里的字和右边按钮之间的空 */
private val BUTTON_GAP = 12.dp
private val ROW_HEIGHT = 56.dp
private val USER_AVATAR = 32.dp
private val USER_AVATAR_GAP = 12.dp
private val SECTION_GAP = 16.dp

/** 还没取到名单时画几行占位 */
private const val BONE_ROWS = 3

/** 屏蔽页上面切换的两栏 */
private enum class BlockTab(val label: String) { Users("用户"), Posts("帖子") }

/** 屏蔽页：登录后切换用户和帖子，没登录时只有帖子；用户是站点的屏蔽名单，进来时重新取，帖子是在首页、推荐阅读左滑屏蔽、存在本机的 */
@Composable
fun BlocksScreen(
    forum: Forum,
    onBack: () -> Unit,
    onAdd: () -> Unit,
    onOpenProfile: (uid: Long, name: String?) -> Unit,
    onOpenPost: (PostTarget) -> Unit,
) {
    val vm: BlocksViewModel = viewModel { BlocksViewModel(forum.blocks, forum.blockedPosts, forum.actionScope) }
    val session by forum.login.session.collectAsStateWithLifecycle()
    val blockList by forum.blocks.list.collectAsStateWithLifecycle()
    val posts by forum.blockedPosts.posts.collectAsStateWithLifecycle()
    val loggedIn = session is SessionState.LoggedIn
    var chosen by rememberSaveable { mutableStateOf(BlockTab.Users) }
    val tab = if (loggedIn) chosen else BlockTab.Posts
    val width = Modifier.pageWidth()
    val listState = rememberLazyListState()

    LaunchedEffect(loggedIn) { if (loggedIn) vm.refresh() }

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("屏蔽") },
                navigation = { BackButton(onBack) },
                actions = { if (tab == BlockTab.Users) PlainIconButton(onClick = onAdd) { Icon(Icons.Filled.Add, contentDescription = "添加要屏蔽的用户") } },
                lined = listState.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(vm.toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        LazyColumn(
            Modifier.padding(padding).fillMaxSize(),
            state = listState,
            contentPadding = PaddingValues(bottom = SECTION_GAP),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            if (loggedIn) {
                item(key = "tabs") {
                    Segmented(BlockTab.entries, tab, BlockTab::label, { chosen = it }, width.padding(horizontal = ROW_PADDING, vertical = 4.dp))
                }
            }
            item(key = "gap") { Spacer(Modifier.height(SECTION_GAP)) }
            when (tab) {
                BlockTab.Posts -> posts(posts.all, onOpenPost, vm::unblockPost)
                BlockTab.Users -> users(blockList, vm.buttons, vm::refresh, onOpenProfile)
            }
        }
    }
}

/** 屏蔽页的操作：进来时重新取名单，解除屏蔽的人和帖子；已经有名单时再取失败、解除失败都提示一次 */
internal class BlocksViewModel(private val blocks: Blocks, private val blockedPosts: BlockedPosts, actionScope: CoroutineScope) : ViewModel() {
    val toasts = ToastState()

    val buttons = BlockButtons(blocks, viewModelScope, actionScope) { toasts.show(Toast.failed(it)) }

    private val refreshing = Work(viewModelScope, Throwable::userMessage) { toasts.show(Toast.failed(it)) }

    fun refresh() = refreshing.start { blocks.refresh() }

    /** 屏蔽的帖子存在这台手机上，解除马上生效 */
    fun unblockPost(postId: Long) = blockedPosts.unblock(postId)
}

/** 用户一栏：名单没到时是占位，取不到时写原因和重试，没有时写一句，有时一人一行 */
private fun LazyListScope.users(list: BlockList, buttons: BlockButtons, onRetry: () -> Unit, onOpenProfile: (Long, String?) -> Unit) {
    val width = Modifier.pageWidth()
    when (list) {
        is BlockList.Failed -> item(key = "users-error") { ListNote(list.reason, width, action = "重试", onAction = onRetry) }
        BlockList.Loading, BlockList.LoggedOut -> item(key = "users-bones") {
            Skeleton { GroupCard { repeat(BONE_ROWS) { UserBone() } } }
        }
        is BlockList.Loaded -> members(list.members, buttons, onOpenProfile, width)
    }
}

private fun LazyListScope.members(members: List<SiteUser>, buttons: BlockButtons, onOpenProfile: (Long, String?) -> Unit, width: Modifier) {
    if (members.isEmpty()) {
        item(key = "users-empty") { ListNote("还没有屏蔽的用户", width) }
        return
    }
    itemsIndexed(members, key = { _, member -> "user-${member.uid}" }) { index, member ->
        GroupRow(
            first = index == 0,
            last = index == members.lastIndex,
            modifier = Modifier.animateItem(),
            dividerStart = ROW_PADDING + USER_AVATAR + USER_AVATAR_GAP,
            onClick = { member.uid?.let { onOpenProfile(it, member.name) } },
        ) {
            UserRow(member, busy = buttons.changing(member.uid), enabled = !buttons.busy || buttons.changing(member.uid)) { member.uid?.let(buttons::unblock) }
        }
    }
}

/** 帖子一栏：没有时写一句，有时一个帖子一行 */
private fun LazyListScope.posts(posts: List<BlockedPost>, onOpenPost: (PostTarget) -> Unit, onUnblock: (Long) -> Unit) {
    val width = Modifier.pageWidth()
    if (posts.isEmpty()) {
        item(key = "posts-empty") { ListNote("还没有屏蔽的帖子", width) }
        return
    }
    itemsIndexed(posts, key = { _, post -> "post-${post.postId}" }) { index, post ->
        GroupRow(
            first = index == 0,
            last = index == posts.lastIndex,
            modifier = Modifier.animateItem(),
            onClick = { onOpenPost(PostTarget(post.postId, post.title)) },
        ) {
            PostRow(post) { onUnblock(post.postId) }
        }
    }
}

/** 一个屏蔽的人：头像、名字，右边"解除"。正在解除他时按钮里转圈，正在解除别人时按钮不能点 */
@Composable
private fun UserRow(member: SiteUser, busy: Boolean, enabled: Boolean, onUnblock: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = ROW_HEIGHT).padding(horizontal = ROW_PADDING),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Avatar(member.uid, USER_AVATAR)
        Spacer(Modifier.width(USER_AVATAR_GAP))
        Text(nameOrUid(member.name, member.uid), style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        UnblockButton(busy = busy, enabled = enabled, onClick = onUnblock)
    }
}

/** 一个屏蔽的帖子：帖子摘要，时间是屏蔽时列表卡片上的时间，右边"解除" */
@Composable
private fun PostRow(post: BlockedPost, onUnblock: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(horizontal = ROW_PADDING, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        PostBrief(
            title = post.title,
            authorUid = post.authorUid,
            authorName = post.authorName,
            category = post.category,
            readLimit = null,
            time = post.lastActive?.let { dayTitle(localDay(it)) },
            modifier = Modifier.weight(1f),
        )
        UnblockButton(busy = false, enabled = true, onClick = onUnblock)
    }
}

/** 名单和帖子每行右边的"解除"：灰底小按钮，和前面的字隔开一点；等站点回应时字前面转圈，enabled 为 false 时（正在解除别人）不能点 */
@Composable
private fun UnblockButton(busy: Boolean, enabled: Boolean, onClick: () -> Unit) {
    CapsuleButton("解除", onClick, Modifier.padding(start = BUTTON_GAP), size = ButtonSize.Small, enabled = enabled, busy = busy)
}

/** 名单还没取到时的一行占位 */
@Composable
private fun UserBone() {
    Row(Modifier.fillMaxWidth().heightIn(min = ROW_HEIGHT).padding(horizontal = ROW_PADDING), verticalAlignment = Alignment.CenterVertically) {
        AvatarBone(USER_AVATAR)
        Spacer(Modifier.width(USER_AVATAR_GAP))
        TextBone(MaterialTheme.typography.bodyLarge, Modifier.width(96.dp))
    }
}

