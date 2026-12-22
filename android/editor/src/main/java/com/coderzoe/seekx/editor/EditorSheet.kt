package com.coderzoe.seekx.editor

import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.AnchoredDraggableState
import androidx.compose.foundation.gestures.DraggableAnchors
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.anchoredDraggable
import androidx.compose.foundation.gestures.animateTo
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.PAGE_TRANSITION_MS
import com.coderzoe.seekx.ui.isShortWindow
import com.coderzoe.seekx.ui.sheetSurface
import kotlin.math.roundToInt
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.first

/** 半屏时面板正文（顶上短横到工具栏）最矮多高，放不下时只有整页 */
private val HALF_MIN_BODY = 200.dp

/** 面板不在整页时上边的圆角和阴影 */
private val SHEET_CORNER = 16.dp
private val SHEET_SHADOW = 6.dp

/** 顶上的短横多大，和它占的那一行多高 */
private val GRIP_WIDTH = 32.dp
private val GRIP_THICKNESS = 4.dp
private val GRIP_ROW = 12.dp

/** 面板停住的三档 */
internal enum class SheetStop { Full, Half, Closed }

/** 编辑面板的位置：drag 的位置是面板顶边离页面顶上多远，整页时在状态栏下面，半屏时面板正文和上面的页面各占键盘区以上的一半，收起时在页面最底下；半屏那一档按键盘区的最终高度算（[KeyboardArea.coveredTarget]），画的时候再挪回键盘还没走完的那一段（[keyboardLag]） */
@Stable
internal class SheetPosition {
    val drag = AnchoredDraggableState(SheetStop.Closed)

    private val anchors get() = drag.anchors

    /** 有没有半屏这一档 */
    val halfAllowed: Boolean get() = anchors.hasPositionFor(SheetStop.Half)

    /** 打开时停在哪一档 */
    val openStop: SheetStop get() = if (halfAllowed) SheetStop.Half else SheetStop.Full

    /** 面板停住时盖住页面底部多高，拖动和动画途中不变 */
    val covered: Int
        get() {
            if (anchors.size == 0) return 0
            val settled = drag.settledValue.takeIf(anchors::hasPositionFor) ?: SheetStop.Full
            return (anchors.positionOf(SheetStop.Closed) - anchors.positionOf(settled)).roundToInt()
        }

    /** 面板在整页以下，画圆角和阴影 */
    val belowFull: Boolean
        get() = anchors.size > 0 && !drag.offset.isNaN() && drag.offset > anchors.positionOf(SheetStop.Full) + 0.5f

    /** 按页面高度 height、状态栏高度 top、键盘区的最终高度 coveredTarget 和键盘本身的高度 keyboardHeight 定三档的位置；minBody 为 null 或半屏的正文比它矮时没有半屏，原来停在半屏、现在没有半屏时换到整页 */
    fun place(height: Int, top: Int, coveredTarget: Int, keyboardHeight: Int, minBody: Int?) {
        val body = (height - top - maxOf(keyboardHeight, coveredTarget)) / 2
        val half = if (minBody != null && body >= minBody) height - coveredTarget - body else null
        val next = DraggableAnchors {
            SheetStop.Full at top.toFloat()
            if (half != null) SheetStop.Half at half.toFloat()
            SheetStop.Closed at height.toFloat()
        }
        val target = drag.targetValue.let { if (it == SheetStop.Half && half == null) SheetStop.Full else it }
        drag.updateAnchors(next, target)
    }

    /** 面板顶边现在离页面顶上多远，还没定过位置时在 height（最底下） */
    fun top(height: Int): Int = drag.offset.takeUnless { it.isNaN() }?.roundToInt() ?: height

    /** 面板量多高：在半屏以上时铺到页面底下；低于半屏时保持半屏的高度往下滑，里面的内容不被压扁 */
    fun height(height: Int): Int {
        val lowest = anchors.positionOf(openStop).takeUnless { it.isNaN() }?.roundToInt() ?: 0
        return height - minOf(top(height), lowest)
    }

    /** 键盘还没走完的那一段，面板往下挪多少：半屏和更低时整个面板跟着键盘走；整页时面板不动，只有工具栏跟着键盘走 */
    fun keyboardLag(coveredNow: Int, coveredTarget: Int): Int = ((coveredTarget - coveredNow) * halfness()).roundToInt()

    /** 工具栏底边离面板底边多高 */
    fun toolbarLift(coveredNow: Int, coveredTarget: Int): Int = coveredNow + keyboardLag(coveredNow, coveredTarget)

    /** 有多接近半屏：整页时 0，半屏和更低时 1，在两档之间拖动时按位置算 */
    private fun halfness(): Float {
        if (!halfAllowed || drag.offset.isNaN()) return 0f
        val full = anchors.positionOf(SheetStop.Full)
        val half = anchors.positionOf(SheetStop.Half)
        return ((drag.offset - full) / (half - full)).coerceIn(0f, 1f)
    }
}

/** 编辑面板：按 position 放在页面上，open 时升到半屏（没有半屏时整页），不 open 时落到最底下、落完调 onGone，用户拖到最底下时调 onDismiss；content 的参数不为 null 时是按住能拖面板的那一块要加的修饰 */
@Composable
internal fun EditorSheet(
    position: SheetPosition,
    keyboardArea: KeyboardArea,
    open: Boolean,
    onDismiss: () -> Unit,
    onGone: () -> Unit,
    content: @Composable (handle: Modifier?) -> Unit,
) {
    val statusBars = WindowInsets.safeDrawing.only(WindowInsetsSides.Top)
    val short = isShortWindow()
    val rounded by remember(position) { derivedStateOf { position.belowFull } }
    val opened by rememberUpdatedState(open)
    val shape = if (rounded) RoundedCornerShape(topStart = SHEET_CORNER, topEnd = SHEET_CORNER) else RectangleShape
    Surface(
        color = MaterialTheme.colorScheme.sheetSurface,
        shape = shape,
        shadowElevation = if (rounded) SHEET_SHADOW else 0.dp,
        modifier = Modifier
            .layout { measurable, constraints ->
                val height = constraints.maxHeight
                position.place(
                    height = height,
                    top = statusBars.getTop(this),
                    coveredTarget = keyboardArea.coveredTarget(this),
                    keyboardHeight = keyboardArea.panelHeight,
                    minBody = if (short) null else HALF_MIN_BODY.roundToPx(),
                )
                val placeable = measurable.measure(Constraints.fixed(constraints.maxWidth, position.height(height)))
                layout(constraints.maxWidth, height) {
                    placeable.place(0, position.top(height) + position.keyboardLag(keyboardArea.coveredNow(this), keyboardArea.coveredTarget(this)))
                }
            }
            .consumeWindowInsets(statusBars),
    ) {
        content(if (position.halfAllowed) Modifier.anchoredDraggable(position.drag, Orientation.Vertical) else null)
    }

    LaunchedEffect(position, open) {
        snapshotFlow { position.drag.anchors.size }.first { it > 0 }
        if (open) {
            position.drag.animateTo(position.openStop, tween(PAGE_TRANSITION_MS))
        } else {
            position.drag.animateTo(SheetStop.Closed, tween(PAGE_TRANSITION_MS))
            onGone()
        }
    }
    LaunchedEffect(position) {
        snapshotFlow { position.drag.settledValue }.drop(1).collect { if (it == SheetStop.Closed && opened) onDismiss() }
    }
}

/** 面板顶上的短横：告诉人这里能按住拖 */
@Composable
internal fun SheetGrip() {
    Box(Modifier.fillMaxWidth().height(GRIP_ROW), contentAlignment = Alignment.Center) {
        Box(Modifier.size(GRIP_WIDTH, GRIP_THICKNESS).background(MaterialTheme.colorScheme.outlineVariant, CircleShape))
    }
}
