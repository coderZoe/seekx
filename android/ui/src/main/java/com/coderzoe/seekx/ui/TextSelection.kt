package com.coderzoe.seekx.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.magnifier
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.text.TextRange

/** 长按时先选中什么：私信选整条，和微信一样；帖子和个人说明选手指下面的一个词，再拖把手一个字一个字地调 */
enum class SelectionStart { Word, All }

/** 里面的正文段落可以长按选字，同一时间只有一处选中，点别处就取消，复制后用 toasts 提示；选字的样子照微信 */
@Composable
fun SelectableArea(start: SelectionStart, toasts: ToastState, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val selection = remember(start) { TextSelection(start) }
    val copy = rememberCopyText(toasts::show)
    CompositionLocalProvider(LocalTextSelection provides selection) {
        Box(
            modifier
                .onGloballyPositioned { selection.area = it }
                .pointerInput(selection) { selectionGestures(selection) }
                .magnifier(sourceCenter = { selection.magnified }),
        ) {
            content()
            SelectionOverlay(selection) { text -> copy("选中的文字", text) }
        }
    }
}

/** 选区的两头 */
internal enum class Handle { Start, End }

/** 一个选字区域里的选中状态：同一时间只有一段文字里有选中的部分 */
@Stable
internal class TextSelection(private val firstSelects: SelectionStart) {
    var text by mutableStateOf<SelectableText?>(null)
        private set
    var range by mutableStateOf(TextRange.Zero)
        private set

    /** 正在拖的那一头，没在拖时为 null */
    var moving by mutableStateOf<Handle?>(null)
        private set

    /** 拖动时手指对着的那个字在选字区域里的位置，放大镜照着它；没在拖时没有位置，放大镜就不出来 */
    var magnified by mutableStateOf(Offset.Unspecified)
        private set

    /** 选字区域在页面上的位置，把手和按钮条按它摆 */
    var area: LayoutCoordinates? = null

    /** 选中了整段 */
    val all: Boolean get() = text?.let { range.min == 0 && range.max == it.length } == true

    /** 长按 text 里的 position 开始选，选不出东西时返回 false */
    fun start(text: SelectableText, position: Offset): Boolean {
        val first = text.firstRange(position, firstSelects) ?: return false
        this.text = text
        range = first
        moving = null
        return true
    }

    fun rangeOf(text: SelectableText): TextRange? = range.takeIf { this.text === text }

    fun clear() {
        text = null
        moving = null
        magnified = Offset.Unspecified
    }

    /** 这段文字不在页面上了，选的是它就取消 */
    fun forget(text: SelectableText) {
        if (this.text === text) clear()
    }

    fun selectAll() {
        text?.let { range = TextRange(0, it.length) }
    }

    /** 选中的原文，表情写成短代码 */
    fun copied(): String? = text?.shown?.copied(range)

    fun beginDrag(handle: Handle) {
        moving = handle
    }

    /** 正在拖的那一头挪到 point 对着的那个字，拖过另一头时两头互换，选区始终从前到后、至少一个字 */
    fun dragTo(point: Offset) {
        val text = text ?: return
        val handle = moving ?: return
        val area = area ?: return
        val coordinates = text.coordinates?.takeIf { it.isAttached } ?: return
        magnified = point
        val current = if (handle == Handle.Start) range.min else range.max
        val fixed = if (handle == Handle.Start) range.max else range.min
        val next = text.boundaryAt(coordinates.localPositionOf(area, point), current, isEnd = handle == Handle.End)
        if (next == fixed) return
        range = TextRange(minOf(next, fixed), maxOf(next, fixed))
        moving = if (next < fixed) Handle.Start else Handle.End
    }

    fun endDrag() {
        moving = null
        magnified = Offset.Unspecified
    }

    /** handle 那一头所在的那一行在选字区域里的位置：横坐标是那一头，上下是那一行的上下沿；这段文字不在页面上时为 null */
    fun caretInArea(handle: Handle): Rect? {
        val text = text ?: return null
        val caret = text.caret(if (handle == Handle.Start) range.min else range.max, isEnd = handle == Handle.End) ?: return null
        return toArea(text, caret)
    }

    /** 选中的这一段在选字区域里占的地方 */
    fun boundsInArea(): Rect? {
        val text = text ?: return null
        return toArea(text, text.bounds(range) ?: return null)
    }

    private fun toArea(text: SelectableText, rect: Rect): Rect? {
        val area = area?.takeIf { it.isAttached } ?: return null
        val coordinates = text.coordinates?.takeIf { it.isAttached } ?: return null
        return Rect(area.localPositionOf(coordinates, rect.topLeft), area.localPositionOf(coordinates, rect.bottomRight))
    }
}

internal val LocalTextSelection = staticCompositionLocalOf<TextSelection?> { null }
