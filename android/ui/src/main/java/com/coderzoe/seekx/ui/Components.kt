package com.coderzoe.seekx.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage

private val TAG_SHAPE = RoundedCornerShape(6.dp)
private val TAG_OUTLINE_WIDTH = 1.dp
private val TAG_PADDING_H = 6.dp
private val TAG_PADDING_V = 2.dp
private val COMPACT_TAG_SHAPE = RoundedCornerShape(4.dp)
private val COMPACT_TAG_PADDING_H = 4.dp
private val COMPACT_TAG_PADDING_V = 1.dp
private val STAT_BONE = 24.dp
private const val UNKNOWN_NUMBER = "—"

@Composable
fun Avatar(uid: Long?, size: Dp, modifier: Modifier = Modifier) {
    val circle = modifier.size(size).clip(CircleShape).background(MaterialTheme.colorScheme.surfaceVariant)
    if (uid == null) {
        Box(circle)
    } else {
        AsyncImage(
            model = rememberAvatarRequest(uid),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = circle,
        )
    }
}


/** 标签的大小：Regular 是单独放的标签，Compact 是跟在人名后面的小角标 */
enum class TagSize { Regular, Compact }

/** 小标签。color 和 background 是字和底的颜色，不给时是分区名那样的中性色 */
@Composable
fun Tag(
    text: String,
    modifier: Modifier = Modifier,
    color: Color = MaterialTheme.colorScheme.onSecondaryContainer,
    background: Color = MaterialTheme.colorScheme.secondaryContainer,
    size: TagSize = TagSize.Regular,
) {
    Text(
        text = text,
        style = size.textStyle,
        color = color,
        maxLines = 1,
        modifier = modifier.tagBackground(SolidColor(background), size),
    )
}

/** 标签上字的样式 */
internal val TagSize.textStyle: TextStyle
    @Composable get() = if (this == TagSize.Compact) MaterialTheme.typography.badge else MaterialTheme.typography.labelSmall

/** 标签的底和内边距。pill 为 true 时是两头半圆的胶囊形，左右多留一些 */
internal fun Modifier.tagBackground(background: Brush, size: TagSize, pill: Boolean = false): Modifier {
    val compact = size == TagSize.Compact
    val shape = when {
        pill -> CircleShape
        compact -> COMPACT_TAG_SHAPE
        else -> TAG_SHAPE
    }
    return background(background, shape).padding(
        horizontal = if (compact && !pill) COMPACT_TAG_PADDING_H else TAG_PADDING_H,
        vertical = if (compact) COMPACT_TAG_PADDING_V else TAG_PADDING_V,
    )
}

/** 只画一圈细线、不填底色的小标签外形，大小和内边距和 [tagBackground] 一样 */
internal fun Modifier.tagOutline(color: Color, size: TagSize): Modifier =
    border(TAG_OUTLINE_WIDTH, color, if (size == TagSize.Compact) COMPACT_TAG_SHAPE else TAG_SHAPE).tagBackground(SolidColor(Color.Transparent), size)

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

/** 普通大小的 [Tag] 的占位，和标签一样高 */
@Composable
fun TagBone(width: Dp, modifier: Modifier = Modifier) {
    val line = with(LocalDensity.current) { MaterialTheme.typography.labelSmall.lineHeight.toDp() }
    Bone(modifier.size(width, line + TAG_PADDING_V * 2), TAG_SHAPE)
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
