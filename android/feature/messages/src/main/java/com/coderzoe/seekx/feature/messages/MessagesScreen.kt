package com.coderzoe.seekx.feature.messages

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.outlined.Email
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.SystemNotice
import com.coderzoe.seekx.data.ChatSummary
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.NoticeLists
import com.coderzoe.seekx.data.NoticeTab
import com.coderzoe.seekx.data.SessionState
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.AvatarBone
import com.coderzoe.seekx.ui.ButtonPress
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.MetaText
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.StatusAction
import com.coderzoe.seekx.ui.StatusView
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.UnreadBadge
import com.coderzoe.seekx.ui.WithUnreadBadge
import com.coderzoe.seekx.ui.accentTile
import com.coderzoe.seekx.ui.blueAccent
import com.coderzoe.seekx.ui.coralAccent
import com.coderzoe.seekx.ui.mintAccent
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.relativeTime
import java.time.Instant

private val ENTRY_SIZE = 52.dp
private val ENTRY_ICON = 28.dp
private val ENTRY_SHAPE = RoundedCornerShape(percent = 30)
private val ROW_AVATAR = 48.dp

/** 私信列表还在取时画几行占位，最后一句那行多长 */
private const val CONVERSATION_BONES = 6
private const val PREVIEW_BONE = 0.7f

/** 下面列表的一行：真人私信，或者放其他系统通知的那一行 */
private sealed interface InboxRow {
    val time: Instant?

    data class Chat(val summary: ChatSummary) : InboxRow {
        override val time get() = summary.conversation.time
    }

    data class System(val latest: SystemNotice.Other?, val unread: Int) : InboxRow {
        override val time get() = latest?.time
    }
}

/** 消息页：通知没开时最上面一条提示（关掉后不再出现），然后是三个通知入口，下面是私信和系统通知，按时间排列 */
@Composable
fun MessagesScreen(
    forum: Forum,
    onLogin: () -> Unit,
    onOpenNotices: (NoticeTab) -> Unit,
    onOpenChat: (uid: Long, name: String?) -> Unit,
    onFindMembers: () -> Unit,
    toasts: ToastState,
    bottomBar: @Composable () -> Unit,
) {
    val vm: MessagesViewModel = viewModel { MessagesViewModel(forum.notices, forum.chats) }
    val session by forum.login.session.collectAsStateWithLifecycle()
    val conversations by forum.chats.conversations.collectAsStateWithLifecycle()
    val notices by forum.notices.lists.collectAsStateWithLifecycle()
    val tipClosed by forum.settings.notificationTipClosed.collectAsStateWithLifecycle()
    val notificationsAllowed = rememberNotificationsAllowed()
    val enable = rememberEnableNotifications(forum.settings)
    val loggedIn = session is SessionState.LoggedIn
    val uid = session.user?.uid

    // 登录、换账号后各取一次：换了账号时对话和通知都回到还没取过
    LaunchedEffect(uid) { if (uid != null) vm.open() }
    val listState = rememberLazyListState()

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("消息") },
                actions = { if (loggedIn) PlainIconButton(onClick = onFindMembers) { Icon(Icons.Filled.Add, contentDescription = "找人") } },
                lined = loggedIn && listState.canScrollBackward,
            )
        },
        bottomBar = bottomBar,
        snackbarHost = { ToastHost(toasts) },
    ) { padding ->
        when {
            !loggedIn -> LoggedOut(expired = session is SessionState.Expired, onLogin, Modifier.padding(padding))
            else -> RefreshBox(
                refreshing = vm.pulling,
                onRefresh = { vm.pull(toasts) },
                modifier = Modifier.padding(padding).fillMaxSize(),
            ) {
                InboxList(conversations, notices, vm.error, listState, onOpenNotices, onOpenChat) {
                    if (!notificationsAllowed && !tipClosed) {
                        NotificationTip(
                            "打开消息通知",
                            enable,
                            Modifier.padding(top = 8.dp),
                            detail = "有人回复你、给你发私信时提醒你",
                            onClose = forum.settings::closeNotificationTip,
                        )
                    }
                }
            }
        }
    }
}

/** 最上面的提示（top），通知入口和下面的列表：私信和系统通知两样都取到了才一起显示，取失败时显示已经取到的和错误 */
@Composable
private fun InboxList(
    conversations: List<ChatSummary>?,
    notices: NoticeLists,
    error: String?,
    listState: LazyListState,
    onOpenNotices: (NoticeTab) -> Unit,
    onOpenChat: (uid: Long, name: String?) -> Unit,
    top: @Composable () -> Unit,
) {
    val others = notices.others
    val complete = conversations != null && others != null
    val rows = if (complete || error != null) inboxRows(conversations.orEmpty(), others, notices.unread(NoticeTab.System)) else emptyList()
    LazyColumn(Modifier.fillMaxSize(), state = listState) {
        item(key = "top") { Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) { top() } }
        item(key = "entries") { Entries(notices, onOpenNotices) }
        items(rows, key = { row -> if (row is InboxRow.Chat) "chat-${row.summary.conversation.peer.uid ?: row.summary.conversation.lastId}" else "system" }) { row ->
            when (row) {
                is InboxRow.Chat -> {
                    val conversation = row.summary.conversation
                    ConversationRow(
                        avatarUid = conversation.peer.uid,
                        name = nameOrUid(conversation.peer.name, conversation.peer.uid),
                        preview = conversation.preview,
                        time = conversation.time,
                        unread = row.summary.unread,
                    ) { conversation.peer.uid?.let { onOpenChat(it, conversation.peer.name) } }
                }
                is InboxRow.System -> ConversationRow(
                    avatarUid = NodeSeek.SYSTEM_UID,
                    name = "系统通知",
                    preview = row.latest?.text ?: "暂无其他通知",
                    time = row.time,
                    unread = row.unread,
                ) { onOpenNotices(NoticeTab.System) }
            }
        }
        when {
            error != null -> item(key = "status") {
                Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) { ListNote(error) }
            }
            !complete -> item(key = "bones") {
                Skeleton { Column { repeat(CONVERSATION_BONES) { ConversationBone() } } }
            }
        }
    }
}

/** 私信和系统通知那一行，按时间从新到旧。系统通知还没取到时没有那一行 */
private fun inboxRows(conversations: List<ChatSummary>, others: List<SystemNotice.Other>?, systemUnread: Int): List<InboxRow> =
    (conversations.map(InboxRow::Chat) + listOfNotNull(others?.let { InboxRow.System(it.firstOrNull(), systemUnread) })).sortedByDescending { it.time }

@Composable
private fun Entries(notices: NoticeLists, onOpen: (NoticeTab) -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(Modifier.fillMaxWidth().padding(vertical = 20.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
        Entry("赞和鸡腿", R.drawable.ic_entry_reactions, scheme.coralAccent, notices.unread(NoticeTab.Reactions)) {
            onOpen(NoticeTab.Reactions)
        }
        Entry("关注的人", R.drawable.ic_entry_following, scheme.blueAccent, notices.unread(NoticeTab.Following)) {
            onOpen(NoticeTab.Following)
        }
        Entry("评论和@", R.drawable.ic_entry_comments, scheme.mintAccent, notices.unread(NoticeTab.Comments)) {
            onOpen(NoticeTab.Comments)
        }
    }
}

/** 一个通知入口：彩色图标放在同色的淡底上 */
@Composable
private fun Entry(label: String, @DrawableRes icon: Int, accent: Color, unread: Int, onClick: () -> Unit) {
    val tile = MaterialTheme.colorScheme.accentTile(accent)
    Column(
        Modifier.clickable(interactionSource = null, indication = ButtonPress, onClick = onClick),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        WithUnreadBadge(unread) {
            Box(Modifier.size(ENTRY_SIZE).clip(ENTRY_SHAPE).background(tile), contentAlignment = Alignment.Center) {
                Icon(painterResource(icon), contentDescription = null, tint = accent, modifier = Modifier.size(ENTRY_ICON))
            }
        }
        Spacer(Modifier.height(8.dp))
        Text(label, style = MaterialTheme.typography.bodyMedium)
    }
}

/** 一个对话：头像、名字、最后一句、时间。unread 是没看的条数，有没看的但数不出几条时为 null，显示红点 */
@Composable
private fun ConversationRow(
    avatarUid: Long?,
    name: String,
    preview: String,
    time: Instant?,
    unread: Int?,
    onClick: () -> Unit,
) {
    ConversationLayout(
        modifier = Modifier.clickable(onClick = onClick),
        avatar = { Avatar(avatarUid, ROW_AVATAR) },
        top = {
            Text(
                text = name,
                style = MaterialTheme.typography.titleSmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            MetaText(relativeTime(time))
        },
        bottom = {
            Text(
                text = preview.lineSequence().joinToString(" "),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            when {
                unread == null -> UnreadDot(Modifier.padding(start = 8.dp))
                unread > 0 -> UnreadBadge(unread)
            }
        },
    )
}

/** 对话的占位，和 [ConversationRow] 用同一个排版 */
@Composable
private fun ConversationBone() {
    val type = MaterialTheme.typography
    ConversationLayout(
        modifier = Modifier,
        avatar = { AvatarBone(ROW_AVATAR) },
        top = {
            TextBone(type.titleSmall, Modifier.width(72.dp))
            Spacer(Modifier.weight(1f))
            TextBone(type.bodySmall, Modifier.width(36.dp))
        },
        bottom = { TextBone(type.bodyMedium, Modifier.fillMaxWidth(PREVIEW_BONE)) },
    )
}

/** 对话的排版：左边头像，右边上一行名字和时间，下一行最后一句 */
@Composable
private fun ConversationLayout(
    modifier: Modifier,
    avatar: @Composable () -> Unit,
    top: @Composable RowScope.() -> Unit,
    bottom: @Composable RowScope.() -> Unit,
) {
    Row(modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        avatar()
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, content = top)
            Row(verticalAlignment = Alignment.CenterVertically, content = bottom)
        }
    }
}

/** 没登录时占满页面的提示，登录已失效时写失效和重新登录 */
@Composable
private fun LoggedOut(expired: Boolean, onLogin: () -> Unit, modifier: Modifier) {
    if (expired) {
        StatusView(Icons.Outlined.Email, "登录已失效", modifier, detail = "重新登录后查看消息", action = StatusAction("重新登录", onLogin))
    } else {
        StatusView(Icons.Outlined.Email, "登录后查看消息", modifier, action = StatusAction("登录 NodeSeek", onLogin))
    }
}
