package com.coderzoe.seekx.ui

import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.addOutline
import androidx.compose.ui.input.pointer.SuspendingPointerInputModifierNode
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionOnScreen
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.GlobalPositionAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.SemanticsModifierNode
import androidx.compose.ui.node.requireDensity
import androidx.compose.ui.node.requireLayoutDirection
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsPropertyReceiver
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toSize

/** 名字这类文字做锚点时的轮廓：贴着字的圆角框 */
val TEXT_ANCHOR_SHAPE = RoundedCornerShape(4.dp)

/** 用户卡片挨着放的那一块在屏幕上的范围和轮廓：卡片放在它上面、放不下就放下面，遮罩在轮廓那里留空 */
class CardAnchor(val bounds: Rect, val outline: Path)

/** coordinates 这一块按 shape 的轮廓做锚点；它已经不在界面上时为 null */
private fun cardAnchor(coordinates: LayoutCoordinates, shape: Shape, density: Density, layoutDirection: LayoutDirection): CardAnchor? {
    if (!coordinates.isAttached) return null
    val bounds = Rect(coordinates.positionOnScreen(), coordinates.size.toSize())
    val outline = Path().apply {
        addOutline(shape.createOutline(bounds.size, layoutDirection, density))
        translate(bounds.topLeft)
    }
    return CardAnchor(bounds, outline)
}


/** 点头像或名字打开这个人的卡片，卡片挨着被点的这一块放，shape 是它的轮廓；没有 uid 或这里不能打开卡片时不能点 */
fun Modifier.openUserOnClick(
    uid: Long?,
    name: String?,
    openUser: ((uid: Long, name: String?, anchor: CardAnchor?) -> Unit)?,
    shape: Shape = CircleShape,
): Modifier = if (uid == null || openUser == null) this else this then OpenUserElement(uid, name, shape, openUser)

private data class OpenUserElement(
    val uid: Long,
    val name: String?,
    val shape: Shape,
    val openUser: (uid: Long, name: String?, anchor: CardAnchor?) -> Unit,
) : ModifierNodeElement<OpenUserNode>() {
    override fun create() = OpenUserNode(this)

    override fun update(node: OpenUserNode) {
        node.element = this
    }
}

/** 点了打开卡片，同时记着自己在屏幕上的位置；读屏也能点 */
private class OpenUserNode(var element: OpenUserElement) : DelegatingNode(), GlobalPositionAwareModifierNode, SemanticsModifierNode {
    private var coordinates: LayoutCoordinates? = null

    init {
        delegate(SuspendingPointerInputModifierNode { detectTapGestures { open() } })
    }

    override fun onGloballyPositioned(coordinates: LayoutCoordinates) {
        this.coordinates = coordinates
    }

    override fun SemanticsPropertyReceiver.applySemantics() {
        role = Role.Button
        onClick {
            open()
            true
        }
    }

    private fun open() {
        val anchor = coordinates?.let { cardAnchor(it, element.shape, requireDensity(), requireLayoutDirection()) }
        element.openUser(element.uid, element.name, anchor)
    }
}
