package com.coderzoe.seekx.feature.messages

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.CommentNotice
import com.coderzoe.seekx.core.LotteryDraw
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.NoticeTab
import com.coderzoe.seekx.editor.EditorScaffold
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.CardAnchor
import com.coderzoe.seekx.ui.ImageViewer
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.StatusAction
import com.coderzoe.seekx.ui.StatusView
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.rememberLinkContext

/** 一个通知列表：点一条打开帖子并跳到那一层，只显示新通知时下面是"查看历史消息" */
@Composable
fun NoticeScreen(
    forum: Forum,
    tab: NoticeTab,
    onBack: () -> Unit,
    onOpenPost: (PostTarget) -> Unit,
    onOpenLottery: (LotteryDraw) -> Unit,
    onOpenChat: (uid: Long, name: String?) -> Unit,
    onOpenUser: (uid: Long?, name: String?, anchor: CardAnchor?) -> Unit,
) {
    val vm: NoticeViewModel = viewModel { NoticeViewModel(forum, tab) }
    val contents by forum.notices.contents.collectAsStateWithLifecycle()
    var viewedImage by rememberSaveable { mutableStateOf<String?>(null) }
    val context = rememberLinkContext(onOpenPost, { onOpenChat(it, null) }, { viewedImage = it }, vm.toasts::show, onOpenUser = onOpenUser, onOpenLottery = onOpenLottery)
    val listState = rememberLazyListState()

    EditorScaffold(vm.editor, vm.editorTools, vm.sending, vm::sendReply, vm::closeReply, vm.toasts) { covered ->
        Scaffold(
            topBar = {
                TopBar(title = { Text(tab.title) }, navigation = { BackButton(onBack) }, lined = listState.canScrollBackward)
            },
        ) { padding ->
            RefreshBox(
                refreshing = vm.pulling,
                onRefresh = vm::pull,
                modifier = Modifier.padding(padding).fillMaxSize(),
            ) {
                val shown = vm.shown
                val error = vm.error
                when {
                    shown == null && error != null ->
                        StatusView(Icons.Outlined.Warning, "加载失败", detail = error, action = StatusAction("重试", vm::load))
                    shown == null -> NoticeListBone(Modifier.fillMaxSize())
                    shown.isEmpty() -> StatusView(Icons.Outlined.Notifications, "还没有通知")
                    else -> LazyColumn(state = listState, modifier = Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = covered)) {
                        items(shown, key = { it.key }) { row ->
                            NoticeRowView(
                                row = row,
                                contents = contents,
                                upvoted = row is CommentNotice && row.commentId in vm.upvoted,
                                upvoting = row is CommentNotice && row.commentId in vm.upvoting,
                                context = context,
                                onOpenPost = onOpenPost,
                                onReply = vm::startReply,
                                onUpvote = vm::upvote,
                            )
                        }
                        if (vm.hasHistory) item(key = "history") { ShowHistory(vm::showAll) }
                    }
                }
            }
        }
    }

    viewedImage?.let { ImageViewer(it) { viewedImage = null } }

    LaunchedEffect(listState) {
        snapshotFlow { listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0 }.collect(vm::onScrolled)
    }
}

/** 只显示新通知时列表下面的一行灰字，点了显示全部 */
@Composable
private fun ShowHistory(onClick: () -> Unit) {
    Box(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 18.dp), contentAlignment = Alignment.Center) {
        Text("查看历史消息", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
