package com.coderzoe.seekx.feature.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Email
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.LotteryDraw
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.OutgoingState
import com.coderzoe.seekx.data.SessionState
import com.coderzoe.seekx.editor.MarkdownToolStrip
import com.coderzoe.seekx.ui.ActionSheet
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.Backdrop
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.ImageViewer
import com.coderzoe.seekx.ui.MoreMenu
import com.coderzoe.seekx.ui.PlainPress
import com.coderzoe.seekx.ui.PopupMenuItem
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.SelectableArea
import com.coderzoe.seekx.ui.SelectionStart
import com.coderzoe.seekx.ui.StatusAction
import com.coderzoe.seekx.ui.StatusView
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.backdropSource
import com.coderzoe.seekx.ui.isShortWindow
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.rememberBackdrop
import com.coderzoe.seekx.ui.rememberLinkContext

private val TITLE_AVATAR = 26.dp

/** 和一个人的私信对话：最新的在最下面，隔了一段时间的消息上面写时间，菜单里开关 Markdown、进对方主页，对方等级低时最上面提醒交易风险；没登录时只有去登录 */
@Composable
fun ChatScreen(
    forum: Forum,
    uid: Long,
    name: String?,
    onBack: () -> Unit,
    onOpenPost: (PostTarget) -> Unit,
    onOpenLottery: (LotteryDraw) -> Unit,
    onOpenChat: (uid: Long, name: String?) -> Unit,
    onOpenProfile: (uid: Long, name: String?) -> Unit,
    onLogin: () -> Unit,
) {
    val vm: ChatViewModel = viewModel { ChatViewModel(forum, uid) }
    val session by forum.login.session.collectAsStateWithLifecycle()
    val loggedIn = session is SessionState.LoggedIn
    val toolsExpanded by vm.editorChoices.toolbarExpanded.collectAsStateWithLifecycle()
    val markdown by vm.editorChoices.chatMarkdown.collectAsStateWithLifecycle()
    val chat by vm.chat.collectAsStateWithLifecycle()
    val outgoing by vm.outgoing.collectAsStateWithLifecycle()
    var viewedImage by rememberSaveable { mutableStateOf<String?>(null) }

    /** 点了感叹号、正在选重发还是删除的那条 */
    var failedKey by rememberSaveable { mutableStateOf<Long?>(null) }
    val context = rememberLinkContext(onOpenPost, { onOpenChat(it, null) }, { viewedImage = it }, vm.toasts::show, onOpenProfile = onOpenProfile, onOpenLottery = onOpenLottery)
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val short = isShortWindow()
    val peerName = name ?: chat?.peer?.user?.name
    val listState = rememberLazyListState()

    Scaffold(
        contentWindowInsets = WindowInsets.safeDrawing,
        topBar = {
            TopBar(
                title = { ChatTitle(uid, peerName) { onOpenProfile(uid, peerName) } },
                navigation = { BackButton(onBack) },
                actions = { ChatMenu(markdown, vm.editorChoices::toggleChatMarkdown) { onOpenProfile(uid, peerName) } },
                tools = if (short && markdown && loggedIn) ({ MarkdownToolStrip(vm.draft, vm.uploads) }) else null,
                centered = false,
                lined = listState.canScrollForward,
            )
        },
        snackbarHost = { ToastHost(vm.toasts) },
        bottomBar = { if (loggedIn) ChatInput(vm.draft, vm.uploads, markdown, toolsExpanded, vm.editorChoices::toggleToolbar, vm::send) },
    ) { padding ->
        val shown = chat
        val error = vm.error
        when {
            session is SessionState.Expired ->
                StatusView(Icons.Outlined.Email, "登录已失效", Modifier.padding(padding), detail = "重新登录后查看私信", action = StatusAction("重新登录", onLogin))
            !loggedIn -> StatusView(Icons.Outlined.Email, "登录后查看私信", Modifier.padding(padding), action = StatusAction("登录 NodeSeek", onLogin))
            shown != null -> Box(Modifier.padding(padding).fillMaxSize()) {
                val risk = shown.peer?.riskAlert?.takeIf { !vm.riskDismissed }
                val backdrop = rememberBackdrop()
                var alertHeight by remember { mutableIntStateOf(0) }
                ChatList(
                    rows = chatRows(shown.messages, outgoing),
                    state = listState,
                    topInset = if (risk != null) with(LocalDensity.current) { alertHeight.toDp() } else 0.dp,
                    backdrop = backdrop,
                    isMe = session::isMe,
                    context = context,
                    toasts = vm.toasts,
                    onOpenSender = { sender -> onOpenProfile(sender, if (session.isMe(sender)) session.user?.name else peerName) },
                    onFailed = { failedKey = it },
                )
                risk?.let { RiskAlert(it, backdrop, vm::dismissRisk, Modifier.align(Alignment.TopCenter).onSizeChanged { size -> alertHeight = size.height }) }
            }
            error != null -> StatusView(
                icon = Icons.Outlined.Warning,
                title = "加载失败",
                modifier = Modifier.padding(padding),
                detail = error,
                action = StatusAction("重试", vm::retry),
            )
            else -> ChatBone(Modifier.padding(padding).fillMaxSize())
        }
    }

    viewedImage?.let { ImageViewer(it) { viewedImage = null } }
    failedKey?.let { key ->
        ActionSheet(
            title = null,
            onDismiss = { failedKey = null },
            actions = listOf(DialogAction("重发") { vm.resend(key) }, DialogAction("删除", destructive = true) { vm.discard(key) }),
        )
    }

    LaunchedEffect(vm, lifecycle, loggedIn) {
        if (loggedIn) lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) { vm.watch() }
    }
}

/**
 * 对话的消息，rows 从旧到新，最新的排在最下面，停在最下面时跟着新消息往下（[FollowNewest]）；长按能选字复制。
 * topInset 是最上面被浮着的提醒压住多高，列表是 backdrop 的底，提醒的磨砂从这里取；onFailed 给没发出去的那条的编号
 */
@Composable
private fun ChatList(
    rows: List<ChatRow>,
    state: LazyListState,
    topInset: Dp,
    backdrop: Backdrop,
    isMe: (Long) -> Boolean,
    context: ContentContext,
    toasts: ToastState,
    onOpenSender: (Long) -> Unit,
    onFailed: (Long) -> Unit,
) {
    val newestFirst = rows.asReversed()
    FollowNewest(state, newestFirst.firstOrNull())
    SelectableArea(SelectionStart.All, toasts) {
        LazyColumn(
            Modifier.fillMaxSize().backdropSource(backdrop).background(MaterialTheme.colorScheme.background),
            state = state,
            contentPadding = PaddingValues(top = topInset),
            reverseLayout = true,
        ) {
            items(newestFirst, key = { it.key }) { row ->
                when (row) {
                    is ChatRow.Time -> ChatTime(row.label)
                    is ChatRow.Message -> MessageBubble(
                        message = row.message,
                        mine = isMe(row.message.senderUid),
                        outgoing = row.outgoing?.state,
                        context = context,
                        onOpenSender = { onOpenSender(row.message.senderUid) },
                        onFailed = { row.outgoing?.let { onFailed(it.key) } },
                    )
                }
            }
        }
    }
}

/** 右上角的菜单：开关 Markdown 格式，开着时打勾；进对方的主页 */
@Composable
private fun ChatMenu(markdown: Boolean, onToggleMarkdown: () -> Unit, onOpenProfile: () -> Unit) {
    MoreMenu {
        PopupMenuItem("查看主页", icon = rememberVectorPainter(Icons.Outlined.Person), onClick = onOpenProfile)
        PopupMenuItem("Markdown 格式", icon = painterResource(UiR.drawable.ic_text_fields), checked = markdown, onClick = onToggleMarkdown)
    }
}

/** 列表倒着排，最新的一条在最底下：最新的一条换了时，原来停在最底下、或者这条是我刚发的，就接着停在最底下，不让列表留在原来那条上 */
@Composable
private fun FollowNewest(state: LazyListState, newest: ChatRow?) {
    val seen = remember { arrayOf(newest?.key) }
    SideEffect {
        val key = newest?.key
        if (key == seen[0]) return@SideEffect
        seen[0] = key
        val atNewest = state.firstVisibleItemIndex == 0 && state.firstVisibleItemScrollOffset == 0
        val justSent = (newest as? ChatRow.Message)?.outgoing?.state == OutgoingState.Sending
        if (atNewest || justSent) state.requestScrollToItem(0)
    }
}

/** 顶栏左边、返回后面：对方的头像和名字（还不知道时写 uid），点了直接进对方的主页 */
@Composable
private fun ChatTitle(uid: Long, name: String?, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Row(
        modifier.clickable(interactionSource = null, indication = PlainPress, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Avatar(uid, TITLE_AVATAR)
        Spacer(Modifier.width(10.dp))
        Text(nameOrUid(name, uid), style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}
