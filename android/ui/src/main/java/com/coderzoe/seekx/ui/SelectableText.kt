package com.coderzoe.seekx.ui

import android.icu.text.BreakIterator
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitLongPressOrCancellation
import androidx.compose.foundation.text.selection.TextSelectionColors
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.neverEqualPolicy
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange

/** 文字里只为显示加上的部分，复制时去掉 */
internal const val SHOWN_ONLY = "shown-only"

/** 排出来的文字和原文的对应：pieces 记着排出来的每一截来自原文的哪里，复制时按它换回原文 */
internal class ShownText(val text: AnnotatedString, private val source: AnnotatedString, private val pieces: List<Piece>) {
    class Piece(val shownStart: Int, val sourceStart: Int, val length: Int)

    /** 排出来的文字里 range 这一段对应的原文，去掉只为显示加上的部分；表情写成它的短代码 */
    fun copied(range: TextRange): String {
        val from = sourceOffset(range.min)
        val to = sourceOffset(range.max)
        val skipped = source.getStringAnnotations(SHOWN_ONLY, from, to)
        return buildString {
            (from until to).forEach { index -> if (skipped.none { index >= it.start && index < it.end }) append(source[index]) }
        }
    }

    private fun sourceOffset(shown: Int): Int {
        val piece = pieces.lastOrNull { it.shownStart <= shown } ?: return 0
        return piece.sourceStart + minOf(shown - piece.shownStart, piece.length)
    }

    companion object {
        /** 排出来的就是原文 */
        fun same(text: AnnotatedString) = ShownText(text, text, listOf(Piece(0, 0, text.length)))
    }
}

/** 一段能选的文字：排好版的样子和在页面上的位置，按位置找到第几个字、找出一个词；atoms 是只能整个选的部分，colors 是选中底色和把手颜色 */
@Stable
internal class SelectableText(val shown: ShownText, private val atoms: List<TextRange>, val colors: TextSelectionColors) {
    var layout by mutableStateOf<TextLayoutResult?>(null)

    /** 在页面上的位置，跟着滚动更新，把手跟着走 */
    var coordinates by mutableStateOf<LayoutCoordinates?>(null, neverEqualPolicy())

    val length: Int get() = shown.text.length

    /** 长按 position 时先选中的：start 为 [SelectionStart.All] 时是整段，否则是手指下面的一个词 */
    fun firstRange(position: Offset, start: SelectionStart): TextRange? {
        val layout = layout ?: return null
        if (length == 0) return null
        return when (start) {
            SelectionStart.All -> TextRange(0, length)
            SelectionStart.Word -> wordAt(charAt(layout, position))
        }
    }

    /** 拖把手时手指对着的那个字的边界：position 是手指对着的点，current 是把手现在的位置，isEnd 表示是终点的把手；手指越过把手所在那一行半个行高才换行 */
    fun boundaryAt(position: Offset, current: Int, isEnd: Boolean): Int {
        val layout = layout ?: return current
        val line = lineOf(current, isEnd)
        val top = layout.getLineTop(line)
        val bottom = layout.getLineBottom(line)
        val margin = (bottom - top) * SELECTION_LINE_HYSTERESIS
        val target = if (position.y in (top - margin)..(bottom + margin)) line else layout.getLineForVerticalPosition(position.y)
        val middle = (layout.getLineTop(target) + layout.getLineBottom(target)) / 2
        return outsideAtoms(layout, layout.getOffsetForPosition(Offset(position.x, middle)), position.x)
    }

    /** 选区的一头在这段文字里的位置：横坐标和那一行的上下沿。终点在行末时算在这一行，不算到下一行开头 */
    fun caret(offset: Int, isEnd: Boolean): Rect? {
        val layout = layout ?: return null
        val line = lineOf(offset, isEnd)
        val atLineEnd = isEnd && offset == layout.getLineEnd(line) && line < layout.lineCount - 1
        val x = if (atLineEnd) layout.getLineRight(line) else layout.getHorizontalPosition(offset, usePrimaryDirection = true)
        return Rect(x, layout.getLineTop(line), x, layout.getLineBottom(line))
    }

    /** range 这一段文字的选中底色，画在字后面 */
    fun textHighlight(range: TextRange): Path? = layout?.getPathForRange(range.min, range.max)

    /** range 里整个选上的表情所占的方框；表情图是盖在文字上面的，选中色要盖在图上面，像微信那样 */
    fun atomBoxes(range: TextRange): List<Rect> {
        val layout = layout ?: return emptyList()
        return atoms.indices.filter { atoms[it].start >= range.min && atoms[it].end <= range.max }.mapNotNull { layout.placeholderRects.getOrNull(it) }
    }

    /** 选中的这一段占的区域，按钮条放在它上方 */
    fun bounds(range: TextRange): Rect? {
        val start = caret(range.min, isEnd = false) ?: return null
        val end = caret(range.max, isEnd = true) ?: return null
        val layout = layout ?: return null
        val oneLine = start.top == end.top
        val left = if (oneLine) start.left else 0f
        val right = if (oneLine) end.right else layout.size.width.toFloat()
        return Rect(left, start.top, right, end.bottom)
    }

    /** 手指底下的那个字：离手指最近的边界在手指右边时，手指按的是边界前面那个字 */
    private fun charAt(layout: TextLayoutResult, position: Offset): Int {
        val offset = layout.getOffsetForPosition(position).coerceAtMost(length - 1)
        val before = offset - 1
        val sameLine = before >= 0 && layout.getLineForOffset(before) == layout.getLineForOffset(offset)
        return if (sameLine && position.x < layout.getBoundingBox(offset).left) before else offset
    }

    private fun lineOf(offset: Int, isEnd: Boolean): Int {
        val layout = checkNotNull(layout)
        return layout.getLineForOffset(if (isEnd && offset > 0) offset - 1 else offset)
    }

    /** offset 所在的那个词，用系统按词典切分的词，中文也切得开；碰到表情就把表情整个包进来 */
    private fun wordAt(offset: Int): TextRange {
        val words = BreakIterator.getWordInstance()
        words.setText(shown.text.text)
        val end = words.following(offset).takeIf { it != BreakIterator.DONE } ?: length
        val start = words.preceding(end).takeIf { it != BreakIterator.DONE } ?: 0
        return atoms.fold(TextRange(start, end)) { range, atom ->
            if (atom.start < range.max && atom.end > range.min) TextRange(minOf(range.min, atom.start), maxOf(range.max, atom.end)) else range
        }
    }

    /** 落在表情中间的边界挪到表情的一头：手指在表情左半边就挪到它前面，右半边就挪到它后面 */
    private fun outsideAtoms(layout: TextLayoutResult, offset: Int, x: Float): Int {
        val index = atoms.indexOfFirst { offset > it.start && offset < it.end }
        if (index < 0) return offset
        val atom = atoms[index]
        val box = layout.placeholderRects.getOrNull(index) ?: return atom.end
        return if (x < box.center.x) atom.start else atom.end
    }
}

/** 这段文字能被选：长按开始选，选中的文字后面画底色、表情上面盖一层选中色，位置变了告诉选字区域；开始选之后这次按压剩下的事件在最先的一轮就拿走 */
internal fun Modifier.selectableText(text: SelectableText, selection: TextSelection, haptics: Haptics): Modifier = this
    .onGloballyPositioned { text.coordinates = it }
    .pointerInput(text, selection) {
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false)
            val press = awaitLongPressOrCancellation(down.id) ?: return@awaitEachGesture
            if (!selection.start(text, press.position)) return@awaitEachGesture
            haptics.longPress()
            do {
                val event = awaitPointerEvent(PointerEventPass.Initial)
                event.changes.forEach { it.consume() }
            } while (event.changes.any { it.pressed })
        }
    }
    .drawWithContent {
        val range = selection.rangeOf(text)
        if (range != null) text.textHighlight(range)?.let { drawPath(it, text.colors.backgroundColor) }
        drawContent()
        if (range != null) text.atomBoxes(range).forEach { drawRect(text.colors.backgroundColor, it.topLeft, it.size) }
    }
