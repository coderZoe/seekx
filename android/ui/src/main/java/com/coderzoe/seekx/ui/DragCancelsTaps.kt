package com.coderzoe.seekx.ui

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChangeIgnoreConsumed
import kotlin.math.abs

/** 整个窗口的一条规则：手指按下后往任一方向挪过系统的拖动距离（touch slop），这一次按压就不再算点击；装在每个铺满屏幕的窗口最外层，弹出菜单不装 */
fun Modifier.dragCancelsTaps(): Modifier = pointerInput(Unit) {
    awaitEachGesture {
        val down = awaitFirstDown(requireUnconsumed = false)
        val slop = viewConfiguration.touchSlop
        var moved = Offset.Zero
        var dragging = false
        while (true) {
            val event = awaitPointerEvent()
            val change = event.changes.firstOrNull { it.id == down.id } ?: break
            if (!change.pressed) break
            if (!dragging) {
                moved += change.positionChangeIgnoreConsumed()
                dragging = abs(moved.x) >= slop || abs(moved.y) >= slop
            }
            if (dragging) event.changes.forEach { it.consume() }
        }
    }
}
