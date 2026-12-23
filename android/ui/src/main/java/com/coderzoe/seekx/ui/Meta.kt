package com.coderzoe.seekx.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp

private val STAT_BONE = 24.dp
private const val UNKNOWN_NUMBER = "—"

/** 一项统计：数字后面跟着它的名字，两者按文字基线对齐；value 为 null 时 waiting 为 true 画占位，否则显示横线；数字用 numberStyle 和 color，名字用 labelColor */
@Composable
fun Stat(
    value: Int?,
    label: String,
    waiting: Boolean,
    modifier: Modifier = Modifier,
    numberStyle: TextStyle = MaterialTheme.typography.titleSmall,
    color: Color = LocalContentColor.current,
    labelColor: Color = MaterialTheme.colorScheme.onSurfaceVariant,
) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        val onBaseline = Modifier.alignByBaseline()
        when {
            value != null -> Text("$value", style = numberStyle, color = color, modifier = onBaseline)
            waiting -> Box(onBaseline.width(STAT_BONE)) {
                // 空的一行字撑出数字的高度和基线，等数字的时候名字已经在原位，数字来了不跳
                Text("", style = numberStyle)
                TextBone(numberStyle, Modifier.matchParentSize())
            }
            else -> Text(UNKNOWN_NUMBER, style = numberStyle, color = color, modifier = onBaseline)
        }
        Text(label, style = MaterialTheme.typography.bodySmall, color = labelColor, modifier = onBaseline)
    }
}

/** 次要信息的小字 */
@Composable
fun MetaText(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text,
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        maxLines = 1,
        modifier = modifier,
    )
}

@Composable
fun ViewCount(count: Int?) = MetaCount(R.drawable.ic_views, count)

@Composable
fun CommentCount(count: Int?) = MetaCount(R.drawable.ic_comments, count)

@Composable
fun CollectionCount(count: Int?) = MetaCount(R.drawable.ic_star, count)

@Composable
private fun MetaCount(@DrawableRes icon: Int, count: Int?) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Icon(
            painter = painterResource(icon),
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.size(14.dp),
        )
        Spacer(Modifier.width(3.dp))
        MetaText(compactCount(count))
    }
}
