package com.coderzoe.seekx.feature.post

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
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
    val postId = post.postId
    val floor = post.floor
    val vm: PostViewModel = viewModel { PostViewModel(forum, postId, post.title, post.commentCount, floor) }
    val openPost by rememberUpdatedState(onOpenPost)
    val openChat by rememberUpdatedState(onOpenChat)
    val openUser by rememberUpdatedState(onOpenUser)
    val openLottery by rememberUpdatedState(onOpenLottery)
    var viewing by rememberSaveable(stateSaver = ImageAt.Saver) { mutableStateOf<ImageAt?>(null) }
    val session by forum.login.session.collectAsStateWithLifecycle()
    val loggedIn = session is SessionState.LoggedIn
    val canAct = rememberUpdatedState(loggedIn)

    val links = rememberLinkContext(
        onOpenPost = { target -> if (target.postId == postId) vm.jumpTo(target.floor ?: 0) else openPost(target) },
        onOpenChat = { openChat(it, null) },
        onOpenImage = { viewing = ImageAt(null, it) },
        onToast = vm.toasts::show,
        onOpenUser = { uid, name, anchor -> openUser(uid, name, anchor) },
        onOpenLottery = openLottery,
    )
    val context = remember(links, vm) {
        links.copy(
            openFloor = vm::jumpTo,
            uids = vm.feed.uids,
            imageSizes = vm.imageSizes,
            vote = { id -> VoteCard(id, vm.votes, canAct.value) },
            receive = { code -> PostReceiveCard(code, vm.payments, canAct.value) },
        )
    }

    val floorList = rememberFloorListState()
    val listState = floorList.listState
    val blocks by forum.blocks.list.collectAsStateWithLifecycle()
    val knownLevels = forum.levels.known.collectAsStateWithLifecycle()
    val showLevels by forum.settings.showLevels.collectAsStateWithLifecycle()
    val showSignatures by forum.settings.showSignatures.collectAsStateWithLifecycle()
    val blockedReplies by forum.settings.blockedReplies.collectAsStateWithLifecycle()
    val levels = remember(knownLevels, showLevels) { AuthorLevels(knownLevels, forum.levels, showLevels) }
    val opensAtStart = floor == null || NodeSeek.pageOfFloor(floor) == 1

    val toggleOnlyOp: () -> Unit = { if (vm.onlyOp.on) vm.onlyOp.close() else vm.onlyOp.open(floorList.topFloor) }

    /** 正文里看不到标题时，顶栏显示标题。还没有内容时，只有占位里画了标题才看得到 */
    val titleInBar by remember(vm, opensAtStart) {
        derivedStateOf {
            val content = vm.feed.content
            if (content.comments.isEmpty()) !(vm.feed.loading && opensAtStart) else content.firstPage > 1 || listState.firstVisibleItemIndex > 0
        }
    }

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
                Column {
                    TopBar(
                        title = {
                            AnimatedVisibility(titleInBar, enter = fadeIn(), exit = fadeOut()) {
                                vm.feed.content.title?.let { title ->
                                    Text(text = title, style = MaterialTheme.typography.titleLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                }
                            }
                        },
                        navigation = { BackButton(onBack) },
                        actions = {
                            if (vm.feed.content.comments.isNotEmpty()) {
                                if (loggedIn) CollectButton(vm.feed.content.collected, vm.reactions.collecting, vm.reactions::toggleCollected)
                                PostMenu(
                                    url = NodeSeek.postShareUrl(postId),
                                    onlyOp = vm.onlyOp.on,
                                    onToggleOnlyOp = toggleOnlyOp,
                                    onEditPost = if (vm.ownPost) vm::editPost else null,
                                    onMakePrivate = if (vm.ownPost && vm.privacy.available) vm.privacy::makePrivate else null,
                                    onToast = vm.toasts::show,
                                )
                            }
                        },
                        centered = false,
                        lined = listState.canScrollBackward,
                    )
                    OnlyOpBanner(vm.onlyOp)
                }
            },
        ) { padding ->
            RefreshBox(
                refreshing = vm.feed.refreshing,
                onRefresh = vm.feed::refresh,
                modifier = Modifier.padding(padding).fillMaxSize(),
            ) {
                if (vm.feed.content.comments.isEmpty()) {
                    PageStatus(
                        error = vm.feed.error,
                        loading = vm.feed.loading,
                        title = vm.feed.content.title,
                        opensAtStart = opensAtStart,
                        withActions = loggedIn,
                        onRetry = vm.feed::retry,
                        onBack = onBack,
                    )
                } else {
                    SelectableArea(SelectionStart.Word, vm.toasts) {
                        FloorList(
                            feed = vm.feed,
                            actions = vm.takeIf { loggedIn },
                            context = context,
                            state = floorList,
                            blocks = blocks,
                            onlyOp = vm.onlyOp,
                            levels = levels,
                            signatures = showSignatures,
                            folding = blockedReplies == BlockedReplies.Folded,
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
    viewing?.let { at -> PostGallery(vm.feed, blocks, blockedReplies == BlockedReplies.Folded, vm.onlyOp.on, at) { viewing = null } }
    ReactionConfirm(vm.reactions)
    vm.payments.current?.let { payment -> PaymentPanel(payment, onConfirm = vm.payments::confirm, onClose = vm.payments::close) }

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
