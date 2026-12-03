/*
 * Copyright 2023 The Android Open Source Project
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *      http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 * 改自 JetBrains compose-multiplatform-core 里 Compose 在 iOS 上用的回弹（CupertinoOverscrollEffect.ios.kt）：
 * 去掉了裁剪开关（iOS 版交给滚动容器时也不裁剪），改了名字和说明，交给安卓上所有的滚动容器用。
 */

package com.coderzoe.seekx.ui

import androidx.compose.animation.core.AnimationState
import androidx.compose.animation.core.Easing
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.animateTo
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.OverscrollEffect
import androidx.compose.foundation.OverscrollFactory
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.changedToDownIgnoreConsumed
import androidx.compose.ui.input.pointer.changedToUpIgnoreConsumed
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.LayoutAwareModifierNode
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.round
import androidx.compose.ui.unit.toOffset
import androidx.compose.ui.unit.toSize
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.sign
import kotlin.math.sqrt
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.isActive

/** 越拉越费劲的系数：露出来的距离 = (1 − 1 ÷ (拉过头的距离 × 系数 ÷ 容器长度 + 1)) × 容器长度，苹果的值 */
private const val RUBBER_BAND = 0.55f

/** 拉过头以后往回甩、而且甩得够快时，弹回去的弹簧有多硬 */
private const val FLING_BACK_STIFFNESS = 300f

/** 甩到头冲出去、或者松手时还拉在头外面，弹回去的弹簧有多硬：软一些，回得从容 */
private const val SETTLE_STIFFNESS = 120f

/** 拉过头以后往回甩得慢时，改用一段先快后慢的动画回去：拉过头 120dp 以上用最长的 0.4 秒，越少越短，最短 0.2 秒 */
private const val EASE_BACK_FULL_DP = 120f
private const val EASE_BACK_MIN_MS = 200f
private const val EASE_BACK_MAX_MS = 400f
private const val EASE_BACK_DECAY = 6.625f

/** 列表拉到头的回弹，照苹果：拉到头还能继续拖、越拉越费劲，松手弹回去，甩到头时冲出去一小段再弹回来；有下拉刷新的列表，顶上那一头先交给下拉刷新 */
internal data class BounceOverscrollFactory(private val density: Density) : OverscrollFactory {
    override fun createOverscrollEffect(): OverscrollEffect = BounceOverscroll(density.density)
}

/** 往哪个方向滚：一个滚动容器只按最近一次滚动的方向回弹 */
private enum class Axis { Unknown, Vertical, Horizontal }

/** 弹回去的是哪一种：拉过头以后往回甩，或者甩到头、松手后回到头上 */
private enum class Return { FlingBack, Settle }

/** 一个滚动容器的回弹：overscroll 是拉过头的距离（还没换算成越拉越费劲的样子），开头那一头为正、末尾那一头为负，在能滚的范围里时是 0 */
private class BounceOverscroll(private val density: Float) : OverscrollEffect {
    private var axis = Axis.Unknown
    private var containerSize = Size.Zero
    private val overscrollState = mutableStateOf(Offset.Zero)
    private var overscroll: Offset
        get() = overscrollState.value
        set(value) {
            overscrollState.value = value
            redrawnForChange = true
        }
    private var redrawnForChange = true
    private var flingLeftover = Offset.Zero
    private var returning: CoroutineScope? = null

    private val shownOffset: IntOffset get() = overscroll.rubberBanded().round()

    override val isInProgress: Boolean get() = shownOffset.toOffset().getDistance() > 0.5f

    private val bounceNode = BounceNode(offset = { shownOffset }, onSized = { containerSize = it.toSize() }, onDraw = ::onDraw)
    override val node: DelegatableNode get() = bounceNode

    /** 滚动被别的东西打断、又没有动画在跑、手指也已经抬起时，露在外面的部分直接收回去 */
    private fun onDraw() {
        if (!redrawnForChange && isInProgress && bounceNode.pointersDown == 0) overscrollState.value = Offset.Zero
        redrawnForChange = false
    }

    override fun applyToScroll(delta: Offset, source: NestedScrollSource, performScroll: (Offset) -> Offset): Offset {
        returning?.cancel()
        returning = null
        axis = axis.then(delta.axis())
        return when (source) {
            NestedScrollSource.UserInput -> drag(delta, performScroll)
            NestedScrollSource.SideEffect -> fling(delta, performScroll)
            else -> performScroll(delta)
        }
    }

    /** 手指拖：先收回拉过头的部分，剩下的交给内容滚动，滚到头还剩的再拉过头 */
    private fun drag(delta: Offset, performScroll: (Offset) -> Offset): Offset {
        val (x, overscrollX) = takeFromOverscroll(delta.x, overscroll.x)
        val (y, overscrollY) = takeFromOverscroll(delta.y, overscroll.y)
        overscroll = Offset(overscrollX, overscrollY)
        val left = Offset(x, y)
        val unconsumed = left - performScroll(left)
        overscroll += unconsumed
        flingLeftover = Offset.Zero
        return delta - unconsumed
    }

    /** 甩：内容照常滚，滚到头没用完的记下来，甩完以后用它冲出去 */
    private fun fling(delta: Offset, performScroll: (Offset) -> Offset): Offset {
        val unconsumed = delta - performScroll(delta)
        flingLeftover = unconsumed
        return delta - unconsumed
    }

    /** 一个方向上这一下拖动有多少先用来收回拉过头的部分：返回剩下交给内容滚动的量和新的拉过头距离 */
    private fun takeFromOverscroll(delta: Float, overscroll: Float): Pair<Float, Float> {
        val next = overscroll + delta
        return when {
            delta >= 0f && overscroll <= 0f -> if (next > 0f) next to 0f else 0f to next
            delta <= 0f && overscroll >= 0f -> if (next < 0f) next to 0f else 0f to next
            else -> 0f to next
        }
    }

    override suspend fun applyToFling(velocity: Velocity, performFling: suspend (Velocity) -> Velocity) {
        val available = flingBackIfOverscrolled(velocity)
        val left = available - performFling(available)
        val leftover = flingLeftover.along()
        if (leftover == 0f && overscroll == Offset.Zero) return
        animateBack(leftover, left.along(), Return.Settle)
    }

    /** 拉在头外面时往回甩：先弹回头上，剩下的速度再交给内容去甩 */
    private suspend fun flingBackIfOverscrolled(velocity: Velocity): Velocity {
        val v = velocity.along()
        val o = overscroll.along()
        return if ((v <= 0f && o > 0f) || (v >= 0f && o < 0f)) animateBack(0f, v, Return.FlingBack).toVelocity() else velocity
    }

    /** 拉过头的距离回到 0，返回结束时的速度。都按 dp 算，和苹果一样 */
    private suspend fun animateBack(leftover: Float, velocity: Float, reason: Return): Float {
        val start = overscroll.along() + leftover
        val startSign = sign(start)
        var endVelocity = velocity
        val threshold = 0.5f / density
        val spec = when (reason) {
            Return.FlingBack -> {
                val overscrollDp = abs(start) / density
                if (abs(velocity) / density >= sqrt(FLING_BACK_STIFFNESS) * overscrollDp) {
                    spring(stiffness = FLING_BACK_STIFFNESS, visibilityThreshold = threshold)
                } else {
                    tween(durationMillis = easeBackMillis(overscrollDp), easing = Easing { 1f - exp(-EASE_BACK_DECAY * it) })
                }
            }
            Return.Settle -> spring(stiffness = SETTLE_STIFFNESS, visibilityThreshold = threshold)
        }
        returning?.cancel()
        returning = CoroutineScope(currentCoroutineContext())
        returning?.run {
            AnimationState(Float.VectorConverter, start / density, velocity / density).animateTo(0f, spec) {
                overscroll = (value * density).alongOffset()
                endVelocity = this.velocity * density
                if (reason == Return.FlingBack && startSign != 0f && sign(value) != startSign) cancelAnimation()
            }
            returning = null
        }
        if (currentCoroutineContext().isActive) overscroll = Offset.Zero
        if (reason == Return.Settle) endVelocity = 0f
        return endVelocity
    }

    private fun easeBackMillis(overscrollDp: Float): Int {
        val fraction = (overscrollDp / EASE_BACK_FULL_DP).coerceIn(0f, 1f)
        return (EASE_BACK_MIN_MS + fraction * (EASE_BACK_MAX_MS - EASE_BACK_MIN_MS)).toInt()
    }

    private fun Offset.rubberBanded(): Offset {
        if (containerSize.width == 0f || containerSize.height == 0f) return Offset.Zero
        val dp = this / density
        val size = containerSize / density
        return Offset(rubberBand(dp.x, size.width), rubberBand(dp.y, size.height)) * density
    }

    private fun rubberBand(value: Float, length: Float) = sign(value) * (1f - 1f / (abs(value) * RUBBER_BAND / length + 1f)) * length

    private fun Offset.axis(): Axis {
        val horizontal = abs(x) > 0f
        val vertical = abs(y) > 0f
        return when {
            horizontal == vertical -> Axis.Unknown
            horizontal -> Axis.Horizontal
            else -> Axis.Vertical
        }
    }

    private fun Axis.then(next: Axis): Axis = if (next == Axis.Unknown) this else next

    private fun Offset.along(): Float = when (axis) {
        Axis.Unknown -> 0f
        Axis.Vertical -> y
        Axis.Horizontal -> x
    }

    private fun Velocity.along(): Float = Offset(x, y).along()

    private fun Float.alongOffset(): Offset = when (axis) {
        Axis.Unknown -> Offset.Zero
        Axis.Vertical -> Offset(0f, this)
        Axis.Horizontal -> Offset(this, 0f)
    }

    private fun Float.toVelocity(): Velocity = alongOffset().let { Velocity(it.x, it.y) }
}

/** 把滚动容器的内容挪开露出来的距离；同时记着容器多大、有几根手指按着 */
private class BounceNode(
    val offset: Density.() -> IntOffset,
    val onSized: (IntSize) -> Unit,
    val onDraw: () -> Unit,
) : Modifier.Node(), LayoutModifierNode, LayoutAwareModifierNode, DrawModifierNode, PointerInputModifierNode {
    var pointersDown by mutableIntStateOf(0)

    override fun onRemeasured(size: IntSize) = onSized(size)

    override fun onPointerEvent(pointerEvent: PointerEvent, pass: PointerEventPass, bounds: IntSize) {
        if (pass != PointerEventPass.Initial) return
        pointerEvent.changes.forEach { change ->
            if (change.changedToDownIgnoreConsumed()) pointersDown++ else if (change.changedToUpIgnoreConsumed()) pointersDown--
        }
    }

    override fun onCancelPointerInput() {
        pointersDown = 0
    }

    override fun ContentDrawScope.draw() {
        onDraw()
        drawContent()
    }

    override fun MeasureScope.measure(measurable: Measurable, constraints: Constraints): MeasureResult {
        val placeable = measurable.measure(constraints)
        return layout(placeable.width, placeable.height) { placeable.placeWithLayer(offset()) }
    }
}
