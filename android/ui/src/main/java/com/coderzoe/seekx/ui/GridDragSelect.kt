package com.coderzoe.seekx.ui

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.AwaitPointerEventScope
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerId
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.round
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlin.math.abs

/** 手指离宫格顶边、底边多近时宫格开始跟着滚 */
private val AUTOSCROLL_ZONE = 48.dp

/** 手指到了宫格最边上时每秒滚多远，离边越远越慢 */
private val AUTOSCROLL_MAX_SPEED = 1500.dp

private const val NANOS_PER_SECOND = 1_000_000_000f

/**
 * 宫格的多选手势，照手机相册：长按一格进入选择并选中它（已在选择时长按就是开始滑），在选择时按在一格上先横着滑也开始滑；
 * 开始滑以后往哪滑都算，从起点那格到手指下那格（按格子顺序）这一段全选上，起点本来选中时这一段全取消，滑回去时离开这一段的格子恢复原样；
 * 手指往顶边、底边去到了边上一段时宫格跟着滚，越靠边越快。先竖着滑还是滚动宫格，点一下照常交给格子自己。
 * 长按生效时震一下，之后每选中或取消一格轻震一下（[Haptics]）。
 * keys 是能选的格子按顺序的 key（和宫格里的 key 一样），selection 读现在选中的、不在选择时为 null，onChange 换成新的选中（不在选择时长按也会调它，外面据此进入选择）
 */
fun <K : Any> Modifier.gridDragSelect(state: LazyGridState, keys: List<K>, selection: () -> Set<K>?, haptics: Haptics, onChange: (Set<K>) -> Unit): Modifier =
    pointerInput(state, keys, haptics) {
        val indexOfKey = keys.withIndex().associate { it.value to it.index }
        fun indexAt(position: Offset): Int? = state.layoutInfo.visibleItemsInfo
            .firstOrNull { IntRect(it.offset, it.size).contains(position.round()) }
            ?.let { indexOfKey[it.key] }
        val zone = AUTOSCROLL_ZONE.toPx()
        val maxSpeed = AUTOSCROLL_MAX_SPEED.toPx()

        coroutineScope {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                val start = indexAt(down.position) ?: return@awaitEachGesture
                val began = awaitStart(down.id, sideways = selection() != null) ?: return@awaitEachGesture

                val base = selection().orEmpty()
                val adding = keys[start] !in base
                var current = start
                var position = down.position
                var speed = 0f
                var chosen = base
                fun selectUpTo(index: Int, tick: Boolean = true) {
                    current = index
                    val range = keys.subList(minOf(start, index), maxOf(start, index) + 1)
                    val next = if (adding) base + range else base - range.toSet()
                    if (tick && next != chosen) haptics.selectionChanged()
                    chosen = next
                    onChange(next)
                }
                if (began == Began.LongPress) haptics.longPress()
                selectUpTo(start, tick = began == Began.Slide)

                // 手指过了哪里开始自动滚：离边一段的地方，起点已经在这段里时从起点算
                val topEdge = minOf(zone, down.position.y)
                val bottomEdge = maxOf(size.height - zone, down.position.y)
                val scrolling = launch {
                    var last = 0L
                    while (true) {
                        val now = withFrameNanos { it }
                        if (speed != 0f && last != 0L) {
                            state.scrollBy(speed * (now - last) / NANOS_PER_SECOND)
                            indexAt(position)?.takeIf { it != current }?.let(::selectUpTo)
                        }
                        last = now
                    }
                }
                try {
                    while (true) {
                        val change = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == down.id } ?: break
                        change.consume()
                        if (!change.pressed) break
                        position = change.position
                        indexAt(position)?.takeIf { it != current }?.let(::selectUpTo)
                        speed = when {
                            position.y < topEdge -> -maxSpeed * (topEdge - position.y) / topEdge.coerceAtLeast(1f)
                            position.y > bottomEdge -> maxSpeed * (position.y - bottomEdge) / (size.height - bottomEdge).coerceAtLeast(1f)
                            else -> 0f
                        }.coerceIn(-maxSpeed, maxSpeed)
                    }
                } finally {
                    scrolling.cancel()
                }
            }
        }
    }

/** 多选是怎么开始的：按住不动到了长按时间，或者在选择时先横着滑 */
private enum class Began { LongPress, Slide }

/** 等这次按压变成多选：按住不动到了系统的长按时间是长按；sideways 时先横着挪过系统的拖动距离是滑动；先竖着挪、松手或被别处拿走是 null */
private suspend fun AwaitPointerEventScope.awaitStart(pointer: PointerId, sideways: Boolean): Began? =
    when (withTimeoutOrNull(viewConfiguration.longPressTimeoutMillis) { firstMove(pointer, sideways) }) {
        null -> Began.LongPress
        true -> Began.Slide
        false -> null
    }

/** 等手指挪过系统的拖动距离或松手：sideways 时先横着挪是 true，别的都是 false */
private suspend fun AwaitPointerEventScope.firstMove(pointer: PointerId, sideways: Boolean): Boolean {
    var moved = Offset.Zero
    while (true) {
        val change = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == pointer } ?: return false
        if (!change.pressed || change.isConsumed) return false
        moved += change.positionChange()
        if (moved.getDistance() > viewConfiguration.touchSlop) return sideways && abs(moved.x) > abs(moved.y)
    }
}
