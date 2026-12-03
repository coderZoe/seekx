package com.coderzoe.seekx.ui

import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.isSpecified
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.GlobalPositionAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.node.requireGraphicsContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toIntSize

/** 磨砂把后面的内容虚化多少 */
private val FROST_RADIUS = 20.dp

/** 浮层后面的那块内容：[backdropSource] 把它照常画出来，同时记进一个图层，浮在上面的东西用 [frosted] 把压在自己后面的那一截取出来虚化当底 */
@Stable
class Backdrop internal constructor(internal val layer: GraphicsLayer) {
    /** 来源在窗口里的位置，变了浮层跟着重画 */
    internal var origin by mutableStateOf(Offset.Unspecified)
}

@Composable
fun rememberBackdrop(): Backdrop {
    val layer = rememberGraphicsLayer()
    return remember(layer) { Backdrop(layer) }
}

/** 这块内容是 [backdrop] 的来源：照常画出来，同时记进图层给 [frosted] 用；写在 background 前面，连同不透明的底一起记进来 */
fun Modifier.backdropSource(backdrop: Backdrop): Modifier = this
    .onGloballyPositioned { backdrop.origin = it.positionInWindow() }
    .drawWithContent {
        backdrop.layer.record { this@drawWithContent.drawContent() }
        drawLayer(backdrop.layer)
    }

/** 磨砂的底：把 [backdrop] 里压在这一块后面的内容虚化后画出来，上面盖一层半透明的 tint，按 shape 裁边；安卓 12 以下不虚化，只画不透明的 tint；不能带阴影 */
fun Modifier.frosted(backdrop: Backdrop, tint: Color, shape: Shape): Modifier =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) clip(shape).then(FrostedElement(backdrop, tint)) else background(tint.copy(alpha = 1f), shape)

private data class FrostedElement(val backdrop: Backdrop, val tint: Color) : ModifierNodeElement<FrostedNode>() {
    override fun create() = FrostedNode(backdrop, tint)

    override fun update(node: FrostedNode) {
        node.backdrop = backdrop
        node.tint = tint
    }
}

private class FrostedNode(var backdrop: Backdrop, var tint: Color) : Modifier.Node(), DrawModifierNode, GlobalPositionAwareModifierNode {
    private var blurred: GraphicsLayer? = null

    /** 自己在窗口里的位置，挪动了要重新取后面的那一截 */
    private var position = Offset.Unspecified

    override fun onGloballyPositioned(coordinates: LayoutCoordinates) {
        val now = coordinates.positionInWindow()
        if (now != position) {
            position = now
            invalidateDraw()
        }
    }

    override fun onAttach() {
        blurred = requireGraphicsContext().createGraphicsLayer()
    }

    override fun onDetach() {
        blurred?.let(requireGraphicsContext()::releaseGraphicsLayer)
        blurred = null
    }

    override fun ContentDrawScope.draw() {
        val origin = backdrop.origin
        val layer = blurred
        if (origin.isSpecified && position.isSpecified && layer != null) {
            val offset = position - origin
            val radius = FROST_RADIUS.toPx()
            layer.renderEffect = BlurEffect(radius, radius, TileMode.Clamp)
            layer.record(size.toIntSize()) { translate(-offset.x, -offset.y) { drawLayer(backdrop.layer) } }
            drawLayer(layer)
        }
        drawRect(tint)
        drawContent()
    }
}
