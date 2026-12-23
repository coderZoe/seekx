package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.FlowRowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.CollectionCount
import com.coderzoe.seekx.ui.CommentCount
import com.coderzoe.seekx.ui.PostMarks
import com.coderzoe.seekx.ui.Tag
import com.coderzoe.seekx.ui.TagBone
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.ViewCount
import com.coderzoe.seekx.ui.awardSeal
import com.coderzoe.seekx.ui.seal
import kotlin.math.min

/** 标题占位第二行的长度 */
private const val TITLE_TAIL = 0.5f

private val TITLE_TOP = 8.dp
private val TITLE_META_GAP = 10.dp
private val SEAL_SIZE = 62.dp
private val SEAL_TOP = 10.dp
private val SEAL_END = 12.dp
private val SEAL_OUTER_LINE = 2.dp
private val SEAL_INNER_LINE = 1.dp
private val SEAL_RING_GAP = 3.dp
private const val SEAL_TILT = -16f

/** 精品帖的标题右边给印章让出的地方，从屏幕右边算 */
private val SEAL_ROOM = 72.dp

/** 标题区：标题，下面是分区、精品只读等级标记和计数；精品帖右上方盖一枚印章 */
@Composable
internal fun PostTitle(row: PostRow.Title) {
    PostTitleLayout(title = { TitleOrBone(row.title) }, sealed = row.award) {
        row.categoryName?.let { Tag(it) }
        PostMarks(row.award, row.locked, row.readLimit)
        row.views?.let { ViewCount(it) }
        row.comments?.let { CommentCount(it) }
        CollectionCount(row.collections)
    }
}

/** 标题区的占位：分区和计数还没取到。标题从列表点进来时已经知道，直接显示；点链接进来时还不知道（为 null），也是灰块 */
@Composable
internal fun PostTitleBone(title: String?) {
    val meta = MaterialTheme.typography.bodySmall
    PostTitleLayout(title = { TitleOrBone(title) }) {
        TagBone(30.dp)
        TextBone(meta, Modifier.width(40.dp))
        TextBone(meta, Modifier.width(30.dp))
        TextBone(meta, Modifier.width(26.dp))
    }
}

/** 标题区的排版：标题，下面一行分区、标记和计数，放不下时换行；sealed 为 true 时右上方盖一枚精品印章，标题右边给它让出地方 */
@Composable
private fun PostTitleLayout(title: @Composable () -> Unit, sealed: Boolean = false, meta: @Composable FlowRowScope.() -> Unit) {
    Box(Modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth().padding(start = 16.dp, top = TITLE_TOP, end = 16.dp)) {
            Box(if (sealed) Modifier.padding(end = SEAL_ROOM - 16.dp).heightIn(min = SEAL_TOP + SEAL_SIZE - TITLE_TOP - TITLE_META_GAP) else Modifier) { title() }
            Spacer(Modifier.height(TITLE_META_GAP))
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
                itemVerticalAlignment = Alignment.CenterVertically,
                content = meta,
            )
        }
        if (sealed) AwardSeal(Modifier.align(Alignment.TopEnd).padding(top = SEAL_TOP, end = SEAL_END))
    }
}

/** 精品帖标题旁的印章：斜着的圆形双线框，里面写"精品"，带一点透明。下面已经有"精品"标签，读屏时跳过它 */
@Composable
private fun AwardSeal(modifier: Modifier) {
    val color = MaterialTheme.colorScheme.awardSeal
    Box(
        modifier
            .size(SEAL_SIZE)
            .clearAndSetSemantics {}
            .graphicsLayer { rotationZ = SEAL_TILT }
            .drawBehind {
                val outer = SEAL_OUTER_LINE.toPx()
                val inner = SEAL_INNER_LINE.toPx()
                val radius = size.minDimension / 2
                drawCircle(color, radius = radius - outer / 2, style = Stroke(outer))
                drawCircle(color, radius = radius - outer - SEAL_RING_GAP.toPx() - inner / 2, style = Stroke(inner))
            },
        contentAlignment = Alignment.Center,
    ) {
        Text("精品", style = MaterialTheme.typography.seal, color = color)
    }
}

/** 帖子标题，还不知道（为 null）时是两行灰块 */
@Composable
private fun TitleOrBone(title: String?) {
    val style = MaterialTheme.typography.headlineSmall
    if (title != null) {
        Text(text = title, style = style, fontWeight = FontWeight.SemiBold)
    } else {
        Column {
            TextBone(style, Modifier.fillMaxWidth())
            TextBone(style, Modifier.fillMaxWidth(TITLE_TAIL))
        }
    }
}
