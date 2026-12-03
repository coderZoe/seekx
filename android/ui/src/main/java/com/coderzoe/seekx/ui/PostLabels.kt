package com.coderzoe.seekx.ui

import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.ReadLimit

private val POST_ICON_SIZE = 14.dp
private val MARK_ICON_SIZE = 12.dp

/** 说明内容出自哪个帖子：文档小图标加标题，灰色小字一行，标题原样显示；帖子有阅读权限时后面跟 [ReadLimitTag] */
@Composable
fun PostTitleLabel(title: String, modifier: Modifier = Modifier, readLimit: ReadLimit? = null) {
    val scheme = MaterialTheme.colorScheme
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(R.drawable.ic_post), contentDescription = "帖子", tint = scheme.outline, modifier = Modifier.size(POST_ICON_SIZE))
        Spacer(Modifier.width(5.dp))
        Text(
            text = title,
            style = MaterialTheme.typography.bodySmall,
            color = scheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false),
        )
        if (readLimit != null) {
            Spacer(Modifier.width(6.dp))
            ReadLimitTag(readLimit)
        }
    }
}

/** 帖子的精品、只读、阅读等级，按这个顺序排成几个小标签，放进调用处的那一行，没有的不画；要一个个去掉时分开用 [AwardTag]、[ReadOnlyTag]、[ReadLimitTag] */
@Composable
fun PostMarks(award: Boolean, locked: Boolean, readLimit: ReadLimit?) {
    if (award) AwardTag()
    if (locked) ReadOnlyTag()
    readLimit?.let { ReadLimitTag(it) }
}

/** 精品：金色淡底配金色钻石 */
@Composable
fun AwardTag(modifier: Modifier = Modifier) {
    val scheme = MaterialTheme.colorScheme
    MarkTag("精品", scheme.onAwardTile, modifier.tagBackground(SolidColor(scheme.awardTile), TagSize.Regular), painterResource(R.drawable.ic_diamond), scheme.awardIcon)
}

/** 只读：照网页是红字红框，不填底色 */
@Composable
fun ReadOnlyTag(modifier: Modifier = Modifier) {
    val color = MaterialTheme.colorScheme.readOnlyMark
    MarkTag("只读", color, modifier.tagOutline(color, TagSize.Regular))
}

/** 帖子要多少级才能看：红色淡底配锁，一直是红色，要求的等级写成"Lv N"，只有作者能看的写"私有"，和网页一样 */
@Composable
fun ReadLimitTag(readLimit: ReadLimit, modifier: Modifier = Modifier) {
    val scheme = MaterialTheme.colorScheme
    val text = when (readLimit) {
        is ReadLimit.Level -> "Lv ${readLimit.level}"
        ReadLimit.Private -> "私有"
    }
    MarkTag(text, scheme.onReadLimitTile, modifier.tagBackground(SolidColor(scheme.readLimitTile), TagSize.Regular), painterResource(R.drawable.ic_lock))
}

/** 一个标记：和分区标签一样大的小标签，modifier 带着它的底色或细框，字前面可以有一个小图标 */
@Composable
private fun MarkTag(text: String, color: Color, modifier: Modifier, icon: Painter? = null, iconTint: Color = color) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = iconTint, modifier = Modifier.size(MARK_ICON_SIZE))
            Spacer(Modifier.width(2.dp))
        }
        Text(text, style = TagSize.Regular.textStyle, color = color, maxLines = 1)
    }
}
