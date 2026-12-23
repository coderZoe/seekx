package com.coderzoe.seekx.feature.post

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.LotteryDraw
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.BlockedReplies
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.SessionState
import com.coderzoe.seekx.editor.EditorScaffold
import com.coderzoe.seekx.editor.FeeAlert
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.CardAnchor
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.MoreMenu
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.PopupMenuItem
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.SelectableArea
import com.coderzoe.seekx.ui.SelectionStart
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.openOrToast
import com.coderzoe.seekx.ui.reacted
import com.coderzoe.seekx.ui.rememberLinkContext
import com.coderzoe.seekx.ui.shareLink

/** 帖子详情：post 里的标题和评论数打开时先显示，楼层是打开后要跳到的那一层 */
@Composable
fun PostScreen(
    forum: Forum,
    post: PostTarget,
    onBack: () -> Unit,
    onOpenPost: (PostTarget) -> Unit,
    onOpenChat: (uid: Long, name: String?) -> Unit,
    onOpenUser: (uid: Long?, name: String?, anchor: CardAnchor?) -> Unit,
    onOpenLottery: (LotteryDraw) -> Unit,
) {
    val vm: PostViewModel = viewModel { PostViewModel(forum, post.postId, post.title, post.commentCount, post.floor) }
    val feed = vm.feed
    val session by forum.login.session.collectAsStateWithLifecycle()
    val blocks by forum.blocks.list.collectAsStateWithLifecycle()
    val blockedReplies by forum.settings.blockedReplies.collectAsStateWithLifecycle()
    val showSignatures by forum.settings.showSignatures.collectAsStateWithLifecycle()
    val levels = rememberAuthorLevels(forum.levels, forum.settings)
    val loggedIn = session is SessionState.LoggedIn
    val folding = blockedReplies == BlockedReplies.Folded
    val opensAtStart = post.floor.let { it == null || NodeSeek.pageOfFloor(it) == 1 }
    val floorList = rememberFloorListState()
    var viewing by rememberSaveable(stateSaver = ImageAt.Saver) { mutableStateOf<ImageAt?>(null) }
    val links = rememberLinkContext(
        onOpenPost = { target -> if (target.postId == post.postId) vm.jumpTo(target.floor ?: 0) else onOpenPost(target) },
        onOpenChat = { onOpenChat(it, null) },
        onOpenImage = { viewing = ImageAt(null, it) },
        onToast = vm.toasts::show,
        onOpenUser = onOpenUser,
        onOpenLottery = onOpenLottery,
    )
    val context = rememberFloorContext(links, vm, loggedIn)

    EditorScaffold(
        session = vm.composer.target?.session,
        tools = vm.editorTools,
        submitting = vm.composer.submitting,
        onSubmit = vm.composer::submit,
        onClose = vm.composer::close,
        toasts = vm.toasts,
        floating = FLOOR_CONTROLS_HEIGHT,
    ) { covered ->
        Scaffold(
            topBar = {
                PostTopBar(feed, vm.onlyOp, floorList.listState, opensAtStart, onBack) {
                    if (loggedIn) CollectButton(feed.content.collected, vm.reactions.collecting, vm.reactions::toggleCollected)
                    PostMenu(
                        url = NodeSeek.postShareUrl(post.postId),
                        onlyOp = vm.onlyOp.on,
                        onToggleOnlyOp = { if (vm.onlyOp.on) vm.onlyOp.close() else vm.onlyOp.open(floorList.topFloor) },
                        onEditPost = if (vm.ownPost) vm::editPost else null,
                        onMakePrivate = if (vm.ownPost && vm.privacy.available) vm.privacy::makePrivate else null,
                        onToast = vm.toasts::show,
                    )
                }
            },
        ) { padding ->
            RefreshBox(refreshing = feed.refreshing, onRefresh = feed::refresh, modifier = Modifier.padding(padding).fillMaxSize()) {
                if (feed.content.comments.isEmpty()) {
                    PageStatus(feed.error, feed.loading, feed.content.title, opensAtStart, withActions = loggedIn, onRetry = feed::retry, onBack = onBack)
                } else {
                    SelectableArea(SelectionStart.Word, vm.toasts) {
                        FloorList(
                            feed = feed,
                            actions = vm.takeIf { loggedIn },
                            context = context,
                            state = floorList,
                            blocks = blocks,
                            onlyOp = vm.onlyOp,
                            levels = levels,
                            signatures = showSignatures,
                            folding = folding,
                            riskAlert = vm.riskAlert.text,
                            onDismissRiskAlert = vm.riskAlert::dismiss,
                            onCompose = if (loggedIn && vm.writable) vm.composer::compose else null,
                            onOpenImage = { floor, url -> viewing = ImageAt(floor, url) },
                            onFloorsSeen = vm::floorsSeen,
                            bottomSpace = covered,
                        )
                    }
                }
            }
        }
    }

    PostEditPage(vm.postEditor, vm.editorTools)
    FeeAlert(vm.privacy.fee)
    viewing?.let { at -> PostGallery(feed, blocks, folding, vm.onlyOp.on, at) { viewing = null } }
    ReactionConfirm(vm.reactions)
    vm.payments.current?.let { payment -> PaymentPanel(payment, onConfirm = vm.payments::confirm, onClose = vm.payments::close) }
}

/** 楼层正文里的东西怎么显示、点了做什么：链接照 links，本帖的楼层在列表里跳，投票和收款码登录着才能操作 */
@Composable
private fun rememberFloorContext(links: ContentContext, vm: PostViewModel, loggedIn: Boolean): ContentContext {
    val canAct = rememberUpdatedState(loggedIn)
    return remember(links, vm) {
        links.copy(
            openFloor = vm::jumpTo,
            uids = vm.feed.uids,
            imageSizes = vm.imageSizes,
            vote = { id -> VoteCard(id, vm.votes, canAct.value) },
            receive = { code -> PostReceiveCard(code, vm.payments, canAct.value) },
        )
    }
}

/** 顶栏：正文里看不到标题时标题淡入（还没有内容时，占位里画了标题就算看得到），有内容后右边是 actions；下面是只看楼主的提示条 */
@Composable
private fun PostTopBar(feed: PostFeed, onlyOp: OnlyOp, listState: LazyListState, opensAtStart: Boolean, onBack: () -> Unit, actions: @Composable RowScope.() -> Unit) {
    val titleShown by remember(feed, listState, opensAtStart) {
        derivedStateOf {
            val content = feed.content
            if (content.comments.isEmpty()) !(feed.loading && opensAtStart) else content.firstPage > 1 || listState.firstVisibleItemIndex > 0
        }
    }
    Column {
        TopBar(
            title = {
                AnimatedVisibility(titleShown, enter = fadeIn(), exit = fadeOut()) {
                    feed.content.title?.let { Text(it, style = MaterialTheme.typography.titleLarge, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                }
            },
            navigation = { BackButton(onBack) },
            actions = { if (feed.content.comments.isNotEmpty()) actions() },
            centered = false,
            lined = listState.canScrollBackward,
        )
        OnlyOpBanner(onlyOp)
    }
}

/** 收藏按钮：发出去、站点还没回话时星换成同色的小转圈，点了不起作用 */
@Composable
private fun CollectButton(collected: Boolean, busy: Boolean, onClick: () -> Unit) {
    val label = if (collected) "取消收藏" else "收藏"
    val color = if (collected) MaterialTheme.colorScheme.reacted else MaterialTheme.colorScheme.onSurface
    PlainIconButton(onClick = onClick) {
        if (busy) {
            ArcSpinner(22.dp, color, Modifier.semantics { contentDescription = label })
        } else {
            Icon(
                painter = painterResource(UiR.drawable.ic_star),
                contentDescription = label,
                tint = color,
                modifier = Modifier.size(22.dp),
            )
        }
    }
}

/** 鸡腿和反对的确认框 */
@Composable
private fun ReactionConfirm(reactions: PostReactions) {
    val pending = reactions.pending ?: return
    Alert(
        onDismiss = reactions::cancel,
        title = pending.message,
        actions = listOf(DialogAction("取消") {}, DialogAction("确定", onClick = reactions::confirm)),
    )
}

/** 右上角的更多：自己的帖子最上面是编辑帖子、设为私有（为 null 时不显示），接着是只看楼主（打开时打勾）、在浏览器打开、分享 */
@Composable
private fun PostMenu(
    url: String,
    onlyOp: Boolean,
    onToggleOnlyOp: () -> Unit,
    onEditPost: (() -> Unit)?,
    onMakePrivate: (() -> Unit)?,
    onToast: (Toast) -> Unit,
) {
    val context = LocalContext.current
    MoreMenu { close ->
        onEditPost?.let { edit ->
            PopupMenuItem(
                text = "编辑帖子",
                icon = painterResource(UiR.drawable.ic_edit),
                onClick = {
                    close()
                    edit()
                },
            )
        }
        onMakePrivate?.let { makePrivate ->
            PopupMenuItem(
                text = "设为私有",
                icon = painterResource(UiR.drawable.ic_lock),
                onClick = {
                    close()
                    makePrivate()
                },
            )
        }
        PopupMenuItem(
            text = "只看楼主",
            icon = rememberVectorPainter(Icons.Outlined.Person),
            checked = onlyOp,
            onClick = {
                close()
                onToggleOnlyOp()
            },
        )
        PopupMenuItem(
            text = "在浏览器打开",
            icon = painterResource(UiR.drawable.ic_open_in_new),
            onClick = {
                close()
                context.openOrToast(url, onToast)
            },
        )
        PopupMenuItem(
            text = "分享",
            icon = rememberVectorPainter(Icons.Outlined.Share),
            onClick = {
                close()
                context.shareLink(url)
            },
        )
    }
}
