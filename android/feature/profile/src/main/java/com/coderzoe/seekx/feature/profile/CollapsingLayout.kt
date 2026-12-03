package com.coderzoe.seekx.feature.profile

import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.rememberScrollableState
import androidx.compose.foundation.gestures.scrollable
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Constraints
import kotlin.math.roundToInt

/** 头部收起了多少：往上滑时先把头部推上去、推到底再让列表滚动，往下滑时列表先滚回顶部、剩下的再把头部拉下来；offset 从 0（完全展开）到 -range（收到顶栏下面） */
@Stable
internal class CollapseState(offset: Float = 0f) {
    var offset by mutableFloatStateOf(offset)
        private set

    /** 头部最多能推上去多少，量出头部高度时更新 */
    internal var range by mutableFloatStateOf(0f)

    /** 0 是完全展开，1 是完全收起 */
    val fraction: Float get() = if (range > 0f) (-offset / range).coerceIn(0f, 1f) else 0f

    val connection = object : NestedScrollConnection {
        override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
            if (available.y >= 0f) return Offset.Zero
            return Offset(0f, moveBy(available.y))
        }

        override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
            if (available.y <= 0f) return Offset.Zero
            return Offset(0f, moveBy(available.y))
        }
    }

    /** 移动头部，返回实际移动的距离 */
    private fun moveBy(delta: Float): Float {
        val before = offset
        offset = (offset + delta).coerceIn(-range, 0f)
        return offset - before
    }

    companion object {
        val Saver: Saver<CollapseState, Float> = Saver(save = { it.offset }, restore = ::CollapseState)
    }
}

/** 收起的位置和列表的滚动位置一样保存下来，从别的页面返回时还是原来的样子 */
@Composable
internal fun rememberCollapseState(): CollapseState = rememberSaveable(saver = CollapseState.Saver) { CollapseState() }

/** 可收起的头部和下面的内容：sheet 盖住头部底边 overlap 那么高，收起后 sheet 的顶边停在 collapsedTop，高度固定为收起时的高度；在头部上拖和在列表上拖一样，都交给 [CollapseState] 收起或拉下头部 */
@Composable
internal fun CollapsingLayout(
    state: CollapseState,
    collapsedTop: Int,
    overlap: Int,
    header: @Composable () -> Unit,
    sheet: @Composable () -> Unit,
    modifier: Modifier = Modifier,
) {
    val headerDrag = rememberScrollableState { 0f }
    val draggableHeader: @Composable () -> Unit = { Box(Modifier.scrollable(headerDrag, Orientation.Vertical)) { header() } }
    Layout(contents = listOf(draggableHeader, sheet), modifier = modifier.nestedScroll(state.connection)) { (headers, sheets), constraints ->
        val headerPlaceable = headers.single().measure(constraints.copy(minHeight = 0, maxHeight = Constraints.Infinity))
        val sheetHeight = (constraints.maxHeight - collapsedTop).coerceAtLeast(0)
        val sheetPlaceable = sheets.single().measure(Constraints.fixed(constraints.maxWidth, sheetHeight))
        state.range = (headerPlaceable.height - overlap - collapsedTop).coerceAtLeast(0).toFloat()
        layout(constraints.maxWidth, constraints.maxHeight) {
            val offset = state.offset.coerceAtLeast(-state.range).roundToInt()
            headerPlaceable.place(0, offset)
            sheetPlaceable.place(0, headerPlaceable.height - overlap + offset)
        }
    }
}
