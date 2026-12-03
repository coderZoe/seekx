package com.coderzoe.seekx.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Indication
import androidx.compose.foundation.IndicationNodeFactory
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.material3.LocalContentColor
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.node.requireGraphicsContext
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

/** 有底的按钮按下时变淡到多少，照苹果 */
private const val BUTTON_PRESSED_ALPHA = 0.55f

/** 只有字或只有图标的按钮按下时变淡到多少：没有底色衬着，要比有底的更淡才看得出按下了 */
private const val PLAIN_PRESSED_ALPHA = 0.35f

/** 松手以后渐渐回去的时长；按下时是立刻变的 */
private const val RELEASE_MS = 150

/** 按钮的阴影最多伸出按钮多远：能按的东西阴影最高 8dp，安卓的阴影大约伸出它高度的两倍 */
private val SHADOW_ROOM = 16.dp

/** 有底的按钮按下时：整个变淡，连底色、阴影带字 */
val ButtonPress: Indication = Fade(BUTTON_PRESSED_ALPHA)

/** 只有字或只有图标的按钮按下时：变得更淡 */
val PlainPress: Indication = Fade(PLAIN_PRESSED_ALPHA)

/** 列表行、卡片这类整块能点的按下时：上面盖一层所在位置字色的淡色（[pressedOverlay]）。主题把它给所有没指定按下效果的 clickable */
internal object Highlight : IndicationNodeFactory {
    override fun create(interactionSource: InteractionSource): DelegatableNode = HighlightNode(interactionSource)
    override fun equals(other: Any?) = other === this
    override fun hashCode() = System.identityHashCode(this)
}

private class Fade(private val pressedAlpha: Float) : IndicationNodeFactory {
    override fun create(interactionSource: InteractionSource): DelegatableNode = FadeNode(interactionSource, pressedAlpha)
    override fun equals(other: Any?) = other is Fade && other.pressedAlpha == pressedAlpha
    override fun hashCode() = pressedAlpha.hashCode()
}

/** 跟着按下和松开走的进度：按下立刻到 1，松手后渐渐回到 0，松手途中又按下就立刻回到 1；同时有几个按下时全部松开或取消才算松开，一建好就接收按下和松开的消息 */
private abstract class PressNode(private val source: InteractionSource) : Modifier.Node(), DrawModifierNode {
    protected val held = Animatable(0f)

    override fun onAttach() {
        coroutineScope.launch {
            val presses = mutableListOf<PressInteraction.Press>()
            source.interactions.collect { interaction ->
                when (interaction) {
                    is PressInteraction.Press -> presses += interaction
                    is PressInteraction.Release -> presses -= interaction.press
                    is PressInteraction.Cancel -> presses -= interaction.press
                    else -> return@collect
                }
                val down = presses.isNotEmpty()
                launch { if (down) held.snapTo(1f) else held.animateTo(0f, tween(RELEASE_MS)) }
            }
        }
    }
}

private class HighlightNode(source: InteractionSource) : PressNode(source), CompositionLocalConsumerModifierNode {
    override fun ContentDrawScope.draw() {
        drawContent()
        val shown = held.value
        if (shown > 0f) drawRect(pressedOverlay(currentValueOf(LocalContentColor)), alpha = shown)
    }
}

/** 把按钮连同阴影当成一整张图变淡：先画到一块比按钮大一圈的画布上，再整张变淡贴回去 */
private class FadeNode(source: InteractionSource, private val pressedAlpha: Float) : PressNode(source) {
    private var layer: GraphicsLayer? = null

    override fun onAttach() {
        super.onAttach()
        layer = requireGraphicsContext().createGraphicsLayer()
    }

    override fun onDetach() {
        layer?.let(requireGraphicsContext()::releaseGraphicsLayer)
        layer = null
    }

    override fun ContentDrawScope.draw() {
        val shown = held.value
        val layer = layer
        if (shown == 0f || layer == null) {
            drawContent()
            return
        }
        val room = SHADOW_ROOM.roundToPx()
        layer.alpha = 1f - (1f - pressedAlpha) * shown
        layer.topLeft = IntOffset(-room, -room)
        layer.record(IntSize(size.width.roundToInt() + 2 * room, size.height.roundToInt() + 2 * room)) {
            translate(room.toFloat(), room.toFloat()) { this@draw.drawContent() }
        }
        drawLayer(layer)
    }
}
