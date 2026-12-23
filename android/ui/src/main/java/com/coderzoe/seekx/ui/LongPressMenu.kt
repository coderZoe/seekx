package com.coderzoe.seekx.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toSize

/** 点一下时按下效果的形状，紧贴着内容，圆角小一些不切到字 */
private val PRESS_SHAPE = RoundedCornerShape(4.dp)

/** 长按弹出一排操作的一块，照 QQ 资料页长按名字：长按时轻震一下，正上方弹出和选字时一样的按钮条，这一块本身不变色，点了一项、点别处都收起；onClick 不为 null 时点一下做它，actions 为空时长按没反应；longPressLabel 是读屏念的长按做什么 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun LongPressMenu(
    actions: List<TextMenuAction>,
    longPressLabel: String,
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    shape: Shape = PRESS_SHAPE,
    content: @Composable () -> Unit,
) {
    var shown by remember { mutableStateOf(false) }
    var size by remember { mutableStateOf(IntSize.Zero) }
    Box(
        modifier
            .onSizeChanged { size = it }
            .clip(shape)
            .combinedClickable(
                interactionSource = null,
                indication = if (onClick != null) LocalIndication.current else null,
                onLongClickLabel = longPressLabel,
                onLongClick = if (actions.isNotEmpty()) ({ shown = true }) else null,
                onClick = { onClick?.invoke() },
            ),
    ) {
        content()
        if (shown) {
            val close = { shown = false }
            BackHandler(onBack = close)
            TextMenuPopup(
                bounds = Rect(Offset.Zero, size.toSize()),
                actions = actions.map { action -> TextMenuAction(action.label) { close(); action.onClick() } },
                onDismiss = close,
            )
        }
    }
}
