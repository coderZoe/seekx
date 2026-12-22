package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.Ruling
import com.coderzoe.seekx.core.SiteUser
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.Rulings
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.CardAnchor
import com.coderzoe.seekx.ui.GROUP_CARD_GAP
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.LoadMoreNearEnd
import com.coderzoe.seekx.ui.LoadMoreWhenShown
import com.coderzoe.seekx.ui.PagedList
import com.coderzoe.seekx.ui.PagingStatus
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.TEXT_ANCHOR_SHAPE
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.openUserOnClick
import com.coderzoe.seekx.ui.pageWidth
import com.coderzoe.seekx.ui.rememberToastState
import java.time.ZoneId

/** 网页管理记录表的表头，一条记录一张卡，左边一列写它们 */
private val RULING_LABELS = listOf("ID", "关联对象", "动作", "管理员", "时间")

private val FIELD_PADDING = 16.dp
private val LABEL_GAP = 12.dp

/** 第一页还没到时画几张占位卡 */
private const val BONE_CARDS = 3

/** 管理记录：照网页的管理记录表，每条一张卡，左边是表头：ID、关联对象、动作、管理员、时间。名字点了弹用户卡片，"帖子""评论"点了进那一层 */
@Composable
fun RulingsScreen(
    forum: Forum,
    onBack: () -> Unit,
    onOpenUser: (uid: Long, name: String?, anchor: CardAnchor?) -> Unit,
    onOpenPost: (PostTarget) -> Unit,
) {
    val vm: RulingsViewModel = viewModel { RulingsViewModel(forum.rulings) }
    val list = vm.list
    val state = rememberLazyListState()
    val labelWidth = labelWidth(MaterialTheme.typography.bodyMedium)

    val toasts = rememberToastState()
    Scaffold(
        topBar = {
            TopBar(
                title = { Text("管理记录") },
                navigation = { BackButton(onBack) },
                lined = state.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        RefreshBox(refreshing = list.refreshing, onRefresh = { list.refresh(toasts) }, modifier = Modifier.padding(padding).fillMaxSize()) {
            LazyColumn(
                Modifier.fillMaxSize(),
                state = state,
                contentPadding = PaddingValues(bottom = 16.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                rulings(list, labelWidth) { ruling -> RulingCard(ruling, labelWidth, onOpenUser, onOpenPost) }
            }
        }
    }
}

internal class RulingsViewModel(rulings: Rulings) : ViewModel() {
    val list = PagedList(viewModelScope, Throwable::userMessage, Ruling::id, rulings::page).apply { loadMore() }
}

/** 表头那一列的宽度：最长的表头按 style 量出来，字号变大时跟着变宽 */
@Composable
private fun labelWidth(style: TextStyle): Dp {
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    return remember(style, density) { with(density) { RULING_LABELS.maxOf { measurer.measure(it, style).size.width }.toDp() } }
}

/** 第一页没到时是占位，没有记录时是提示，有记录时一条一张卡，最后是加载中、出错或到底了 */
private fun LazyListScope.rulings(list: PagedList<Ruling, *>, labelWidth: Dp, card: @Composable (Ruling) -> Unit) {
    val width = Modifier.pageWidth()
    when {
        list.waitingFirst -> item(key = "bones") {
            LoadMoreWhenShown(list)
            Skeleton { Column { repeat(BONE_CARDS) { RulingBone(labelWidth) } } }
        }
        list.items.isEmpty() -> item(key = "empty") {
            Box(width.padding(top = 32.dp), contentAlignment = Alignment.Center) {
                val error = list.error
                if (error != null) ListNote(error, action = "重试", onAction = list::loadMore) else ListNote("还没有记录")
            }
        }
        else -> {
            itemsIndexed(list.items, key = { _, ruling -> ruling.id }) { index, ruling ->
                LoadMoreNearEnd(list, index, list.items.size)
                card(ruling)
            }
            item(key = "footer") { PagingStatus(list, width.padding(vertical = 12.dp)) }
        }
    }
}

/** 一条记录一张卡，照网页表格的一行：ID、谁的帖子或评论、动作一件一行、管理员、时间 */
@Composable
private fun RulingCard(ruling: Ruling, labelWidth: Dp, onOpenUser: (uid: Long, name: String?, anchor: CardAnchor?) -> Unit, onOpenPost: (PostTarget) -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val style = MaterialTheme.typography.bodyMedium
    val (id, target, actions, admin, time) = RULING_LABELS
    GroupCard(Modifier.padding(top = GROUP_CARD_GAP)) {
        Field(id, labelWidth) { Text("${ruling.id}", style = style) }
        SettingDivider()
        Field(target, labelWidth) {
            UserLink(ruling.target, style, onOpenUser, Modifier.weight(1f, fill = false))
            ruling.floor?.let { floor ->
                Text(" 的 ", style = style)
                Text(
                    text = if (floor.floor == 0) "帖子" else "评论",
                    style = style,
                    color = scheme.primary,
                    modifier = Modifier.clip(TEXT_ANCHOR_SHAPE).clickable { onOpenPost(PostTarget(floor.postId, floor = floor.floor)) },
                )
            }
        }
        SettingDivider()
        Field(actions, labelWidth) { Text(ruling.actions.joinToString("\n"), style = style) }
        SettingDivider()
        Field(admin, labelWidth) { UserLink(ruling.admin, style, onOpenUser, Modifier.weight(1f, fill = false)) }
        ruling.time?.let {
            SettingDivider()
            Field(time, labelWidth) { Text(NodeSeek.rulingTimeText(it, ZoneId.systemDefault()), style = style) }
        }
    }
}

/** 卡里的一行：左边灰色的表头，右边内容 */
@Composable
private fun Field(label: String, labelWidth: Dp, content: @Composable RowScope.() -> Unit) {
    Row(Modifier.fillMaxWidth().padding(horizontal = FIELD_PADDING, vertical = 10.dp)) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.width(labelWidth))
        Spacer(Modifier.width(LABEL_GAP))
        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, content = content)
    }
}

/** 一个人的名字，点了弹出他的卡片 */
@Composable
private fun UserLink(
    user: SiteUser,
    style: TextStyle,
    onOpenUser: (uid: Long, name: String?, anchor: CardAnchor?) -> Unit,
    modifier: Modifier = Modifier,
) {
    Text(
        text = nameOrUid(user.name, user.uid),
        style = style,
        color = MaterialTheme.colorScheme.primary,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        modifier = modifier.openUserOnClick(user.uid, user.name, onOpenUser, TEXT_ANCHOR_SHAPE),
    )
}

/** 一张记录卡的占位：五行，表头和内容 */
@Composable
private fun RulingBone(labelWidth: Dp) {
    val style = MaterialTheme.typography.bodyMedium
    GroupCard(Modifier.padding(top = GROUP_CARD_GAP)) {
        RULING_LABELS.forEachIndexed { index, _ ->
            if (index > 0) SettingDivider()
            Row(Modifier.fillMaxWidth().padding(horizontal = FIELD_PADDING, vertical = 10.dp)) {
                TextBone(style, Modifier.width(labelWidth))
                Spacer(Modifier.width(LABEL_GAP))
                TextBone(style, Modifier.fillMaxWidth(if (index == 2) 0.8f else 0.4f))
            }
        }
    }
}
