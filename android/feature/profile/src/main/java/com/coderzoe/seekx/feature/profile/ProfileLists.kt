package com.coderzoe.seekx.feature.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.MemberComment
import com.coderzoe.seekx.core.MemberPost
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.Records
import com.coderzoe.seekx.data.Visit
import com.coderzoe.seekx.ui.ContentBlock
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.LoadMoreWhenShown
import com.coderzoe.seekx.ui.PagedList
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.pagedItems
import com.coderzoe.seekx.ui.PagingStatus
import com.coderzoe.seekx.ui.PostTitleLabel
import com.coderzoe.seekx.ui.ReadLimitTag
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.visitedTitle

private val CARD_SHAPE = RoundedCornerShape(16.dp)
private const val COMMENT_LINES = 4

/** 第一次加载时画的占位卡片数，列表只会画出屏幕放得下的那几张 */
private const val BONE_CARDS = 8

/** 占位里第二行的长度，以及评论卡片上帖子标题那一行右边空出的长度 */
private const val TITLE_TAIL = 0.56f
private val COMMENT_SOURCE_GAP = 80.dp

/** 说明页占位每行的长度 */
private val README_BONES = listOf(1f, 1f, 0.7f, 0.86f, 0.4f)

/** 没写个人说明页时的提示，和网页一样 */
private const val NO_README = "没有找到readme 🙄"

/** 主页下面圆角区域里（说明、主题帖、评论）内容两边的留白，比帖子楼层松一点 */
internal val SHEET_SIDE = 20.dp

/** 单独一页的列表两边的留白 */
private val PAGE_SIDE = 16.dp

/** 列表的边距：两边各留 side，下面让出导航条 */
@Composable
private fun listPadding(side: Dp) = PaddingValues(
    start = side,
    end = side,
    top = 12.dp,
    bottom = 16.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding(),
)

/** 主题帖和收藏：标题，有阅读权限时后面跟一把锁，点开进入帖子 */
@Composable
internal fun PostList(
    list: PagedList<MemberPost, Int>,
    emptyText: String,
    marked: Records<Long, Visit>,
    side: Dp = PAGE_SIDE,
    state: LazyListState = rememberLazyListState(),
    onOpen: (MemberPost) -> Unit,
) {
    PagedColumn(list, emptyText, side, key = { it.postId }, bone = { PostBone() }, state = state) { post ->
        ListCard(onClick = { onOpen(post) }) {
            Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = post.title,
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.Medium,
                    color = if (post.postId in marked) MaterialTheme.colorScheme.visitedTitle else Color.Unspecified,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                post.readLimit?.let {
                    Spacer(Modifier.width(8.dp))
                    ReadLimitTag(it)
                }
            }
        }
    }
}

/** 评论：每条一张卡片，上面一行是出自哪个帖子和楼层号，主楼写"主楼"，下面是评论文字，站点没给文字时照网页写 [no text]。点开跳到那一层 */
@Composable
internal fun CommentList(list: PagedList<MemberComment, Int>, onOpen: (PostTarget) -> Unit) {
    PagedColumn(list, "还没有评论", SHEET_SIDE, key = { "${it.postId}-${it.floor}" }, bone = { CommentBone() }) { comment ->
        val muted = MaterialTheme.colorScheme.onSurfaceVariant
        ListCard(onClick = { onOpen(PostTarget(comment.postId, comment.title, comment.floor)) }) {
            Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    PostTitleLabel(comment.title, Modifier.weight(1f), comment.readLimit)
                    Spacer(Modifier.width(12.dp))
                    Text(if (comment.floor == 0) "主楼" else "#${comment.floor}", style = MaterialTheme.typography.labelSmall, color = muted)
                }
                if (comment.text.isEmpty()) {
                    Text("[no text]", style = MaterialTheme.typography.bodyMedium, color = muted)
                } else {
                    Text(comment.text, style = MaterialTheme.typography.bodyMedium, maxLines = COMMENT_LINES, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}

/** 个人说明页，按站点的 Markdown 规则显示，没写时显示 [NO_README]，还在等用户信息时画占位 */
@Composable
internal fun ReadmeView(lookup: MemberLookup, context: ContentContext) {
    val member = lookup.member
    val waiting = lookup == MemberLookup.Waiting
    val readme = member?.readme
    val blocks = remember(readme) { readme?.let(NodeSeek::readmeBlocks).orEmpty() }
    LazyColumn(Modifier.fillMaxSize(), contentPadding = listPadding(SHEET_SIDE), userScrollEnabled = !waiting) {
        when {
            waiting -> item {
                Skeleton { Column { README_BONES.forEach { TextBone(MaterialTheme.typography.bodyMedium, Modifier.fillMaxWidth(it)) } } }
            }
            member == null -> Unit
            blocks.isEmpty() -> item {
                Text(
                    text = NO_README,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(top = 8.dp),
                )
            }
            else -> itemsIndexed(blocks) { index, block ->
                ContentBlock(block, context, trimTop = index == 0, trimBottom = index == blocks.lastIndex)
            }
        }
    }
}

/** 一页页往下取的列表：第 1 页没到时画占位，没有内容时显示提示，有内容时才建列表 */
@Composable
private fun <T> PagedColumn(
    list: PagedList<T, *>,
    emptyText: String,
    side: Dp,
    key: (T) -> Any,
    bone: @Composable () -> Unit,
    state: LazyListState = rememberLazyListState(),
    item: @Composable (T) -> Unit,
) {
    if (list.waitingFirst) {
        LoadMoreWhenShown(list)
        Skeleton {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = listPadding(side), verticalArrangement = Arrangement.spacedBy(12.dp), userScrollEnabled = false) {
                items(BONE_CARDS) { bone() }
            }
        }
        return
    }
    if (list.items.isEmpty()) {
        Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(top = 32.dp), contentAlignment = Alignment.TopCenter) {
            PagingStatus(list) { ListNote(emptyText) }
        }
        return
    }

    LazyColumn(Modifier.fillMaxSize(), state = state, contentPadding = listPadding(side), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        pagedItems(list, list.items, key = key) { _, it -> item(it) }
        item(key = "footer") {
            PagingStatus(list, Modifier.fillMaxWidth().padding(vertical = 12.dp))
        }
    }
}

/** 列表里的一张卡片，主题帖、收藏、评论和它们的占位共用 */
@Composable
private fun ListCard(onClick: (() -> Unit)?, content: @Composable () -> Unit) {
    val card = Modifier.clip(CARD_SHAPE).background(MaterialTheme.colorScheme.surfaceContainerLow)
    Box(if (onClick != null) card.clickable(onClick = onClick) else card, propagateMinConstraints = true) { content() }
}

/** 主题帖和收藏卡片的占位：两行标题 */
@Composable
private fun PostBone() {
    ListCard(onClick = null) {
        Column(Modifier.fillMaxWidth().padding(16.dp)) {
            TextBone(MaterialTheme.typography.titleMedium, Modifier.fillMaxWidth())
            TextBone(MaterialTheme.typography.titleMedium, Modifier.fillMaxWidth(TITLE_TAIL))
        }
    }
}

/** 评论卡片的占位：上面出自哪个帖子和楼层号，下面两行评论 */
@Composable
private fun CommentBone() {
    val type = MaterialTheme.typography
    ListCard(onClick = null) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextBone(type.bodySmall, Modifier.weight(1f).padding(end = COMMENT_SOURCE_GAP))
                Spacer(Modifier.width(12.dp))
                TextBone(type.labelSmall, Modifier.width(24.dp))
            }
            Column {
                TextBone(type.bodyMedium, Modifier.fillMaxWidth())
                TextBone(type.bodyMedium, Modifier.fillMaxWidth(TITLE_TAIL))
            }
        }
    }
}

