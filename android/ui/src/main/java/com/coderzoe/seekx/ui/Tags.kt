package com.coderzoe.seekx.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

private val TAG_SHAPE = RoundedCornerShape(6.dp)
private val TAG_OUTLINE_WIDTH = 1.dp
private val TAG_PADDING_H = 6.dp
private val TAG_PADDING_V = 2.dp
private val COMPACT_TAG_SHAPE = RoundedCornerShape(4.dp)
private val COMPACT_TAG_PADDING_H = 4.dp
private val COMPACT_TAG_PADDING_V = 1.dp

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

/** 普通大小的 [Tag] 的占位，和标签一样高 */
@Composable
fun TagBone(width: Dp, modifier: Modifier = Modifier) {
    val line = with(LocalDensity.current) { MaterialTheme.typography.labelSmall.lineHeight.toDp() }
    Bone(modifier.size(width, line + TAG_PADDING_V * 2), TAG_SHAPE)
}
