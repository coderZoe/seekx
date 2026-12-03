package com.coderzoe.seekx.ui

import androidx.compose.animation.core.AnimationSpec
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

private val ACTION_ICON = 22.dp
private val STACKED_GAP = 4.dp
private val SIDE_GAP = 6.dp

/** 左滑的一块怎么动到位：松手后停到位、自动合上、点内容合上、执行时滑出去都用它。不回弹，约 0.3 秒，开头快结尾慢慢停住 */
private val SLIDE: AnimationSpec<Float> = spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessMediumLow)

/** 拉过执行线时，操作的图标和字从原位跳到贴着内容边缘，退回线内时跳回去 */
private val PIN: AnimationSpec<Float> = spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessMedium)

/** 左滑的一块停在哪：合上；露出操作；执行操作，整个滑出去 */
internal enum class Swipe { Closed, Open, Gone }

/** 一个列表里的左滑：同一时间只有一项露着操作，碰列表里别的地方、代码让列表滚动、从头重新取列表时合上（列表要挂上 [swipeGroup]） */
@Stable
class SwipeGroup internal constructor() {
    /** 露着操作的那一项 */
    internal var open by mutableStateOf<SwipeState?>(null)

    /** 列表在屏幕上的位置 */
    internal var list: LayoutCoordinates? = null

    /** 列表里 position 这一点被挡住：有一项露着操作，这一点又不在那一项上 */
    internal fun blocks(position: Offset): Boolean {
        val row = open?.coordinates?.takeIf { it.isAttached } ?: return false
        val list = list?.takeIf { it.isAttached } ?: return false
        return !list.localBoundingBoxOf(row).contains(position)
    }
}

/** listState 是这个列表的滚动状态，reloading 为 true 时在从头重新取整个列表 */
@Composable
fun rememberSwipeGroup(listState: LazyListState, reloading: Boolean = false): SwipeGroup {
    val group = remember(listState) { SwipeGroup() }
    LaunchedEffect(group) {
        snapshotFlow { listState.isScrollInProgress }.collect { scrolling -> if (scrolling) group.open = null }
    }
    LaunchedEffect(group, reloading) { if (reloading) group.open = null }
    return group
}

/** 不是 Lazy 列表、整页一起滚的列表用这个：scrollState 是整页的滚动状态，滚动时合上 */
@Composable
fun rememberSwipeGroup(scrollState: ScrollState): SwipeGroup {
    val group = remember(scrollState) { SwipeGroup() }
    LaunchedEffect(group) {
        snapshotFlow { scrollState.isScrollInProgress }.collect { scrolling -> if (scrolling) group.open = null }
    }
    return group
}

/** 挂在用 group 的列表上：有一项露着操作时，碰列表里别的地方，不管是点还是拖，这一下都只把它合上，不点开也不滚动 */
fun Modifier.swipeGroup(group: SwipeGroup): Modifier = this
    .onGloballyPositioned { group.list = it }
    .pointerInput(group) {
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
            if (!group.blocks(down.position)) return@awaitEachGesture
            down.consume()
            group.open = null
            do {
                val event = awaitPointerEvent(PointerEventPass.Initial)
                event.changes.forEach { it.consume() }
            } while (event.changes.any { it.pressed })
        }
    }

/** 一项左滑现在拉到哪、要停到哪；reveal 是露出操作时内容移开的距离 */
@Stable
internal class SwipeState(private val scope: CoroutineScope, private val group: SwipeGroup, private val reveal: Float) {
    /** 内容往左移开了多少，0 是合上，最多移开整个宽度：拖动和松手后的动画都不会越过这两头 */
    var position by mutableFloatStateOf(0f)
        private set

    /** 停在或正在去的位置 */
    var target by mutableStateOf(Swipe.Closed)
        private set

    /** 这一项的宽度 */
    var width by mutableIntStateOf(0)

    /** 这一项在屏幕上的位置，露着操作时列表用它判断碰到的是不是这一项 */
    var coordinates: LayoutCoordinates? = null

    private var motion: Job? = null

    /** 拉过了执行线 */
    val beyond: Boolean get() = width > 0 && -position >= width * SWIPE_COMMIT_FRACTION

    /** 手指按住拖动：停下正在动的动画，从手指这里接着拖 */
    fun hold() {
        motion?.cancel()
    }

    /** 手指拖了 delta，返回这一下是不是刚拉过执行线 */
    fun drag(delta: Float): Boolean {
        val was = beyond
        place(position + delta)
        return beyond && !was
    }

    /** 松手：拉过执行线就执行；没过时快甩按方向露出操作或合上，慢的看停在哪边近 */
    fun release(velocity: Float, flingVelocity: Float, onAction: () -> Unit) = settle(
        when {
            beyond -> Swipe.Gone
            velocity <= -flingVelocity -> Swipe.Open
            velocity >= flingVelocity -> Swipe.Closed
            position <= -reveal / 2 -> Swipe.Open
            else -> Swipe.Closed
        },
        velocity,
        onAction,
    )

    /** 动到 to，Gone 时整个滑出去后调 onAction */
    fun settle(to: Swipe, velocity: Float = 0f, onAction: () -> Unit = {}) {
        target = to
        if (to == Swipe.Open) group.open = this else forget()
        motion?.cancel()
        motion = scope.launch {
            val end = when (to) {
                Swipe.Closed -> 0f
                Swipe.Open -> -reveal
                Swipe.Gone -> -width.toFloat()
            }
            animate(position, end, velocity, SLIDE) { value, _ -> place(value) }
            if (to == Swipe.Gone) onAction()
        }
    }

    private fun place(value: Float) {
        position = value.coerceIn(-width.toFloat(), 0f)
    }

    /** 不再是露着操作的那一项 */
    fun forget() {
        if (group.open === this) group.open = null
    }
}

/** 左滑露出一个操作的一块：停在露出 width 宽的操作处，点操作或拉过一半松手执行，执行时先整个滑出去再调 onAction；content 自己画底色，group 是所在列表的 [SwipeGroup]，enabled 为 false 时不能滑 */
@Composable
fun SwipeAction(
    label: String,
    color: Color,
    contentColor: Color,
    width: Dp,
    shape: Shape,
    onAction: () -> Unit,
    onClick: () -> Unit,
    group: SwipeGroup,
    modifier: Modifier = Modifier,
    icon: Painter? = null,
    enabled: Boolean = true,
    content: @Composable () -> Unit,
) {
    val density = LocalDensity.current
    val reveal = with(density) { width.toPx() }
    val flingVelocity = with(density) { SWIPE_FLING_VELOCITY.toPx() }
    val haptics = rememberHaptics()
    val scope = rememberCoroutineScope()
    val act by rememberUpdatedState(onAction)
    val swipe = remember(group, reveal) { SwipeState(scope, group, reveal) }
    val beyond by remember(swipe) { derivedStateOf { swipe.beyond } }
    val pin by animateFloatAsState(if (beyond) 1f else 0f, PIN, label = "pin")

    LaunchedEffect(swipe) {
        snapshotFlow { group.open }.collect { open -> if (open !== swipe && swipe.target == Swipe.Open) swipe.settle(Swipe.Closed) }
    }
    LaunchedEffect(swipe, enabled) {
        if (!enabled && swipe.target == Swipe.Open) swipe.settle(Swipe.Closed)
    }
    DisposableEffect(swipe) { onDispose { swipe.forget() } }

    Box(
        modifier
            .clip(shape)
            .onSizeChanged { swipe.width = it.width }
            .onGloballyPositioned { swipe.coordinates = it }
            .semantics { if (enabled) customActions = listOf(CustomAccessibilityAction(label) { act(); true }) },
    ) {
        Box(Modifier.matchParentSize().background(color)) {
            ActionContent(
                Modifier
                    .offset {
                        val resting = swipe.width - reveal
                        val pinned = swipe.width + swipe.position
                        IntOffset((resting + (pinned - resting) * pin).roundToInt(), 0)
                    }
                    .width(width)
                    .fillMaxHeight()
                    .clickable { swipe.settle(Swipe.Gone) { act() } },
            ) {
                icon?.let { Icon(it, contentDescription = null, tint = contentColor, modifier = Modifier.size(ACTION_ICON)) }
                Text(label, style = MaterialTheme.typography.labelLarge, color = contentColor, maxLines = 1)
            }
        }
        Box(
            Modifier
                .offset { IntOffset(swipe.position.roundToInt(), 0) }
                .draggable(
                    state = rememberDraggableState { delta ->
                        if (swipe.drag(delta)) haptics.threshold()
                    },
                    orientation = Orientation.Horizontal,
                    enabled = enabled,
                    onDragStarted = { swipe.hold() },
                    onDragStopped = { velocity -> swipe.release(velocity, flingVelocity) { act() } },
                )
                .clickable { if (swipe.target == Swipe.Open) swipe.settle(Swipe.Closed) else onClick() },
        ) {
            content()
        }
    }
}

/** 露出来的操作的图标和字，居中：竖着放得下时图标在上、字在下，太矮时横着排 */
@Composable
private fun ActionContent(modifier: Modifier, content: @Composable () -> Unit) {
    Layout(content, modifier) { measurables, constraints ->
        val placeables = measurables.map { it.measure(constraints.copy(minWidth = 0, minHeight = 0)) }
        val width = constraints.maxWidth
        val height = constraints.maxHeight
        val stackedGap = STACKED_GAP.roundToPx()
        val stacked = placeables.sumOf { it.height } + stackedGap * (placeables.size - 1)
        layout(width, height) {
            if (stacked <= height) {
                var y = (height - stacked) / 2
                placeables.forEach { it.place((width - it.width) / 2, y); y += it.height + stackedGap }
            } else {
                val sideGap = SIDE_GAP.roundToPx()
                var x = (width - placeables.sumOf { it.width } - sideGap * (placeables.size - 1)) / 2
                placeables.forEach { it.place(x, (height - it.height) / 2); x += it.width + sideGap }
            }
        }
    }
}
