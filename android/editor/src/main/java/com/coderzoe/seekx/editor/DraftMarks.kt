package com.coderzoe.seekx.editor

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.text.input.OutputTransformation
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.snapshots.SnapshotStateMap
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.DraftMark
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.FloorQuoteCard
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.ReplyTag
import com.coderzoe.seekx.ui.ReplyTo
import kotlin.math.ceil

/** 回复标记换成的看不见的字，都是不会从中间断行的空白：宽的和数字一样宽，窄的约五分之一个字 */
private const val WIDE_BLANK = '\u2007'
private const val NARROW_BLANK = '\u202F'

/** 编辑框字号下的尺寸（像素，带小数）：宽空白多宽，补零头用哪个空白、它多宽，一行多高 */
internal class MarkMetrics(val wide: Float, val fill: Char, val fillWidth: Float, val lineHeight: Float)

/** 量出编辑框字号下空白的宽度和一行的高度 */
internal fun measureMarks(measurer: TextMeasurer, style: TextStyle): MarkMetrics {
    fun width(blank: Char) = measurer.measure(blank.toString().repeat(BLANK_SAMPLE), style).multiParagraph.getLineRight(0) / BLANK_SAMPLE
    val wide = width(WIDE_BLANK)
    val narrow = width(NARROW_BLANK)
    val lines = measurer.measure("0\n0\n0", style)
    val lineHeight = lines.getLineBottom(1) - lines.getLineTop(1)
    return if (narrow > 0f) MarkMetrics(wide, NARROW_BLANK, narrow, lineHeight) else MarkMetrics(wide, WIDE_BLANK, wide, lineHeight)
}

private const val BLANK_SAMPLE = 20

/** 胶囊和卡片还没量出大小时先按这个大小留位置，量出来后马上换成真的 */
private val PILL_GUESS = IntSize(160, 60)
private const val CARD_GUESS_HEIGHT = 240


/** 一个标记在编辑框里的样子：原文里 [start, end) 这一段显示成 [blank]，胶囊或卡片盖在上面 */
internal class ShownMark(val mark: DraftMark, val start: Int, val end: Int, val blank: String) {
    val key: String get() = mark.key()
}

/** 记大小用的身份：按内容认，前面打字时位置变了也还是它；内容一样的胶囊、卡片大小也一样 */
private fun DraftMark.key(): String = when (this) {
    is DraftMark.Reply -> "reply-$name-$floor"
    is DraftMark.Quote -> "quote-$quote"
}

/** 帖子 postId 的草稿里每个标记在编辑框里显示成什么：回复标记换成和胶囊一样宽的空白，引用块连同后面的换行换成几行空白；sizes 是胶囊和卡片的大小 */
internal fun shownMarks(text: String, postId: Long?, sizes: Map<String, IntSize>, metrics: MarkMetrics): List<ShownMark> =
    NodeSeek.draftMarks(text, postId).map { mark ->
        when (mark) {
            is DraftMark.Reply -> {
                val width = (sizes[mark.key()] ?: PILL_GUESS).width
                val wide = (width / metrics.wide).toInt()
                val fill = ceil((width - wide * metrics.wide) / metrics.fillWidth).toInt()
                ShownMark(mark, mark.start, mark.end, WIDE_BLANK.toString().repeat(wide) + metrics.fill.toString().repeat(fill))
            }
            is DraftMark.Quote -> {
                val end = if (mark.end < text.length && text[mark.end] == '\n') mark.end + 1 else mark.end
                val height = sizes[mark.key()]?.height ?: CARD_GUESS_HEIGHT
                val lines = ceil(height / metrics.lineHeight).toInt().coerceAtLeast(1)
                ShownMark(mark, mark.start, end, List(lines) { WIDE_BLANK }.joinToString("\n") + text.substring(mark.end, end))
            }
        }
    }

/** 编辑框显示时按 [shownMarks] 把标记换成空白，sizes 是胶囊和卡片的大小，一个输入框只建一个 */
internal fun markPlaceholders(postId: Long?, sizes: Map<String, IntSize>, metrics: MarkMetrics): OutputTransformation = OutputTransformation {
    shownMarks(asCharSequence().toString(), postId, sizes, metrics).asReversed().forEach { replace(it.start, it.end, it.blank) }
}

/** 盖在编辑框上的胶囊和卡片，放在各自那段空白的位置上；layout 是编辑框排好的文字，scroll 是编辑框滚过的距离 */
@Composable
internal fun MarkOverlays(
    text: TextFieldState,
    shown: List<ShownMark>,
    sizes: SnapshotStateMap<String, IntSize>,
    layout: () -> TextLayoutResult?,
    scroll: ScrollState,
    people: Map<String, Long>,
) {
    var removed = 0
    shown.forEach { item ->
        val shownAt = item.start - removed
        removed += item.end - item.start - item.blank.length
        val measured = Modifier.onSizeChanged { sizes[item.key] = it }
        when (val mark = item.mark) {
            is DraftMark.Reply -> ReplyTag(
                listOf(ReplyTo(people[mark.name], mark.floor)),
                Modifier
                    .offset { pillAt(layout(), shownAt, sizes[item.key], scroll.value) }
                    .wrapContentSize(Alignment.TopStart, unbounded = true)
                    .then(measured),
            )
            is DraftMark.Quote -> FloorQuoteCard(
                mark.quote,
                ContentContext(uids = people),
                Modifier
                    .offset { cardAt(layout(), shownAt, item.blank, sizes[item.key], scroll.value) }
                    .wrapContentHeight(Alignment.Top, unbounded = true)
                    .then(measured)
                    .fillMaxWidth(),
            ) {
                PlainIconButton(onClick = { text.removeQuote(mark) }, modifier = Modifier.size(28.dp)) {
                    Icon(Icons.Filled.Close, contentDescription = "去掉这段引用", tint = MaterialTheme.colorScheme.outline, modifier = Modifier.size(16.dp))
                }
            }
        }
    }
}

/** 还没排好或排的是旧文字时，先放到看不见的地方 */
private val NOT_PLACED = IntOffset(0, -100_000)

/** 胶囊放在那段空白的左边、那一行的正中 */
private fun pillAt(layout: TextLayoutResult?, shownAt: Int, size: IntSize?, scrolled: Int): IntOffset {
    if (layout == null || size == null || shownAt >= layout.layoutInput.text.length) return NOT_PLACED
    val line = layout.getLineForOffset(shownAt)
    val top = layout.getLineTop(line)
    val bottom = layout.getLineBottom(line)
    return IntOffset(layout.getBoundingBox(shownAt).left.toInt(), (top + (bottom - top - size.height) / 2).toInt() - scrolled)
}

/** 卡片左边对齐，竖着放在空出的那几行正中 */
private fun cardAt(layout: TextLayoutResult?, shownAt: Int, blank: String, size: IntSize?, scrolled: Int): IntOffset {
    val last = shownAt + blank.trimEnd('\n').length - 1
    if (layout == null || size == null || last >= layout.layoutInput.text.length) return NOT_PLACED
    val top = layout.getLineTop(layout.getLineForOffset(shownAt))
    val bottom = layout.getLineBottom(layout.getLineForOffset(last))
    return IntOffset(0, (top + (bottom - top - size.height) / 2).toInt() - scrolled)
}

/** 去掉一整块引用 */
private fun TextFieldState.removeQuote(mark: DraftMark.Quote) {
    edit { replace(mark.start, mark.removeEnd, "") }
}
