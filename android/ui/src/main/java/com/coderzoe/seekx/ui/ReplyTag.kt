package com.coderzoe.seekx.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp

private val TAG_MAX_WIDTH = 150.dp
private val TAG_EDGE = 8.dp
private val TAG_GAP = 4.dp
private val TAG_INNER_GAP = 4.dp
private val TAG_VERTICAL = 3.dp
private val TAG_AVATAR = 18.dp
private val TAG_ICON = 14.dp

/** 标签里 "#楼层" 的字 */
private val tagTextStyle: TextStyle
    @Composable get() = MaterialTheme.typography.labelMedium

/** 回复标签里的一段：被回复的人（uid 不知道时为 null）在第 floor 层 */
data class ReplyTo(val uid: Long?, val floor: Int)

/** 回复标签：回复箭头，后面每个被回复的人一段，头像和 #楼层；不比一行正文高，最宽 [TAG_MAX_WIDTH]，段多了在标签里左右滑；onOpen 不为 null 时每段能点，跳到那一层 */
@Composable
fun ReplyTag(replies: List<ReplyTo>, modifier: Modifier = Modifier, onOpen: ((Int) -> Unit)? = null) {
    val color = MaterialTheme.colorScheme.primary
    Row(
        modifier
            .widthIn(max = TAG_MAX_WIDTH)
            .clip(CircleShape)
            .background(MaterialTheme.colorScheme.chipFill(color))
            .border(1.dp, MaterialTheme.colorScheme.chipBorder(color), CircleShape)
            .horizontalScroll(rememberScrollState()),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        replies.forEachIndexed { index, reply ->
            Row(
                Modifier
                    .then(if (onOpen != null) Modifier.clickable { onOpen(reply.floor) } else Modifier)
                    .padding(
                        start = if (index == 0) TAG_EDGE else TAG_GAP,
                        end = if (index == replies.lastIndex) TAG_EDGE else TAG_GAP,
                        top = TAG_VERTICAL,
                        bottom = TAG_VERTICAL,
                    ),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(TAG_INNER_GAP),
            ) {
                if (index == 0) Icon(painterResource(R.drawable.ic_reply), contentDescription = null, tint = color, modifier = Modifier.size(TAG_ICON))
                Avatar(reply.uid, TAG_AVATAR)
                Text("#${reply.floor}", style = tagTextStyle, color = color, maxLines = 1)
            }
        }
    }
}

/** 只有一段的回复标签嵌进文字时留多大的位置，和 [ReplyTag] 的排法一致：两边的边距、箭头、头像、两处间隔，加上 "#楼层" 的字 */
internal class ReplyTagSizing(private val measurer: TextMeasurer, private val style: TextStyle, private val density: Density) {
    fun placeholder(floor: Int): Placeholder = with(density) {
        val text = measurer.measure("#$floor", style, maxLines = 1).size
        val width = TAG_EDGE.roundToPx() * 2 + TAG_ICON.roundToPx() + TAG_AVATAR.roundToPx() + TAG_INNER_GAP.roundToPx() * 2 + text.width
        val height = maxOf(TAG_ICON.roundToPx(), TAG_AVATAR.roundToPx(), text.height) + TAG_VERTICAL.roundToPx() * 2
        Placeholder(width.toSp(), height.toSp(), PlaceholderVerticalAlign.TextCenter)
    }
}

/** 按当前的字号和屏幕密度量回复标签 */
@Composable
internal fun rememberReplyTagSizing(): ReplyTagSizing {
    val measurer = rememberTextMeasurer()
    val style = tagTextStyle
    val density = LocalDensity.current
    return remember(measurer, style, density) { ReplyTagSizing(measurer, style, density) }
}
