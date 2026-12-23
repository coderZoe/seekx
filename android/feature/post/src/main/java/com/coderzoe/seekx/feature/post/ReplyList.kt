package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.ReplyEntry
import com.coderzoe.seekx.core.ReplyKind
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.MetaText
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.RichText
import com.coderzoe.seekx.ui.compactBody
import com.coderzoe.seekx.ui.fill
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.openUserOnClick
import com.coderzoe.seekx.ui.softFill

private const val REPLY_PREVIEW_LINES = 3
private val REPLY_CARD_SHAPE = RoundedCornerShape(12.dp)

/** 展开的回复列表，点一条跳到那层 */
@Composable
internal fun ReplyList(row: FloorRow.Replies, context: ContentContext, onFindMore: () -> Unit, onCollapse: () -> Unit) {
    Column(Modifier.padding(bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Spacer(Modifier.size(3.dp, 14.dp).background(MaterialTheme.colorScheme.primary, RoundedCornerShape(1.5.dp)))
            Text("${row.entries.size} 条回复", style = MaterialTheme.typography.labelLarge)
        }
        row.entries.forEach { entry ->
            val floor = entry.comment.floor
            if (floor in row.folded) FoldedReplyCard(floor) { context.openFloor(floor) } else ReplyCard(entry, context) { context.openFloor(floor) }
        }
        if (row.hasMoreAfter) {
            PlainTextButton("后面的页里可能还有回复，继续查找", onFindMore, Modifier.align(Alignment.CenterHorizontally))
        }
        PlainTextButton("收起回复", onCollapse, Modifier.align(Alignment.CenterHorizontally))
    }
}

@Composable
private fun ReplyCard(entry: ReplyEntry, context: ContentContext, onClick: () -> Unit) {
    val comment = entry.comment
    Row(Modifier.replyCard(onClick), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Avatar(comment.author.user.uid, 28.dp, Modifier.openUserOnClick(comment.author.user.uid, comment.author.user.name, context.openUser))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(
                    Modifier.weight(1f),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(
                        text = nameOrUid(comment.author.user.name, comment.author.user.uid),
                        style = MaterialTheme.typography.labelLarge,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    MetaText(if (entry.kind == ReplyKind.Quote) "引用了这层" else "回复了这层")
                }
                MetaText("#${comment.floor}")
            }
            if (entry.preview.isNotEmpty()) {
                CompositionLocalProvider(LocalContentColor provides MaterialTheme.colorScheme.onSurfaceVariant) {
                    RichText(inlines = entry.preview, style = MaterialTheme.typography.compactBody, context = context, maxLines = REPLY_PREVIEW_LINES)
                }
            }
            if (entry.alsoFloors.isNotEmpty()) {
                MetaText("同时回复了 " + entry.alsoFloors.joinToString("、") { "#$it" })
            }
        }
    }
}

/** 回复列表里一条回复的小卡：浅色的底、细边、圆角，点了做 onClick */
@Composable
internal fun Modifier.replyCard(onClick: () -> Unit): Modifier = this
    .fillMaxWidth()
    .clip(REPLY_CARD_SHAPE)
    .background(MaterialTheme.colorScheme.softFill)
    .border(1.dp, MaterialTheme.colorScheme.hairline, REPLY_CARD_SHAPE)
    .clickable(onClick = onClick)
    .padding(12.dp)
