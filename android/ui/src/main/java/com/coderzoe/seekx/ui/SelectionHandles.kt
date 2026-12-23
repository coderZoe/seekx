package com.coderzoe.seekx.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerInputScope
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.round

/** 把手圆点的大小，照微信 */
private val KNOB_SIZE = 18.dp

/** 把手能按到的范围，比圆点大，手指好按 */
private val KNOB_TOUCH = 44.dp

/** 起点的把手挂在起点左下，右上角是直角指着起点；终点的反过来 */
private val START_KNOB = RoundedCornerShape(topStartPercent = 50, topEndPercent = 0, bottomEndPercent = 50, bottomStartPercent = 50)
private val END_KNOB = RoundedCornerShape(topStartPercent = 0, topEndPercent = 50, bottomEndPercent = 50, bottomStartPercent = 50)

/** 两个把手和选区上方的按钮条，按钮条在拖把手时先收起 */
@Composable
internal fun BoxScope.SelectionOverlay(selection: TextSelection, onCopy: (String) -> Unit) {
    val text = selection.text ?: return
    BackHandler(onBack = selection::clear)
    Knob(selection, Handle.Start, text.colors.handleColor)
    Knob(selection, Handle.End, text.colors.handleColor)
    if (selection.moving != null) return
    val bounds = selection.boundsInArea() ?: return
    val actions = listOfNotNull(
        TextMenuAction("复制") {
            selection.copied()?.let(onCopy)
            selection.clear()
        },
        TextMenuAction("全选", selection::selectAll).takeIf { !selection.all },
    )
    TextMenuPopup(bounds, actions)
}

/** 一个把手：挂在那一头所在行的底下；那一头滚出选字区域时不画 */
@Composable
private fun Knob(selection: TextSelection, handle: Handle, color: Color) {
    val shape = if (handle == Handle.Start) START_KNOB else END_KNOB
    Box(
        Modifier
            .layout { measurable, constraints ->
                val placeable = measurable.measure(constraints)
                layout(placeable.width, placeable.height) {
                    selection.knobRect(handle, KNOB_SIZE.toPx())?.let { placeable.place(it.topLeft.round()) }
                }
            }
            .size(KNOB_SIZE)
            .shadow(2.dp, shape)
            .background(color, shape),
    )
}

/** handle 那个圆点在选字区域里占的地方；那一头不在选字区域里时为 null */
private fun TextSelection.knobRect(handle: Handle, size: Float): Rect? {
    val caret = caretInArea(handle) ?: return null
    val area = area ?: return null
    if (caret.bottom < 0f || caret.top > area.size.height) return null
    val left = if (handle == Handle.Start) caret.left - size else caret.left
    return Rect(Offset(left, caret.bottom), Size(size, size))
}

/** 按在 point 的是哪个把手：按到的范围比圆点大，两个都按到时取离得近的 */
private fun TextSelection.knobAt(point: Offset, size: Float, touch: Float): Handle? =
    Handle.entries
        .mapNotNull { handle -> knobRect(handle, size)?.let { handle to it } }
        .filter { (_, rect) -> rect.inflate((touch - size) / 2).contains(point) }
        .minByOrNull { (_, rect) -> (rect.center - point).getDistanceSquared() }
        ?.first

/** 选字区域里的手势：按在把手上就拖它，手指对着的字在把手上方半行；有选中时按在别处就取消，这一下照常交给下面 */
internal suspend fun PointerInputScope.selectionGestures(selection: TextSelection) = awaitEachGesture {
    val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
    if (selection.text == null) return@awaitEachGesture
    val handle = selection.knobAt(down.position, KNOB_SIZE.toPx(), KNOB_TOUCH.toPx())
    if (handle == null) {
        selection.clear()
        return@awaitEachGesture
    }
    val caret = selection.caretInArea(handle) ?: return@awaitEachGesture
    down.consume()
    val grab = Offset(caret.left, (caret.top + caret.bottom) / 2) - down.position
    selection.beginDrag(handle)
    try {
        while (true) {
            val change = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == down.id } ?: break
            change.consume()
            if (!change.pressed) break
            selection.dragTo(change.position + grab)
        }
    } finally {
        selection.endDrag()
    }
}
