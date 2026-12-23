package com.coderzoe.seekx.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties

private val MENU_SHAPE = RoundedCornerShape(14.dp)
private val MENU_SHADOW = 8.dp

/** 菜单最窄多宽：字少的菜单不至于窄得局促，字多的跟着字变宽 */
private val MENU_MIN_WIDTH = 144.dp

private val ITEM_HEIGHT = 48.dp
private val ITEM_PADDING = 16.dp
private val ITEM_ICON = 20.dp
private val ITEM_GAP = 12.dp
private val CHECK_ICON = 24.dp
private val LEVEL_ARROW = 20.dp

/** 铺满窗口的透明层，不抢焦点，手指一按下就调 onTap，这一下的触摸都由它接住。要先于菜单放，压在菜单下面 */
@Composable
private fun OutsideTapCatcher(onTap: () -> Unit) {
    val tap by rememberUpdatedState(onTap)
    Popup(popupPositionProvider = WindowOrigin, onDismissRequest = null, properties = PopupProperties(focusable = false)) {
        Box(
            Modifier.fillMaxSize().pointerInput(Unit) {
                awaitEachGesture {
                    awaitFirstDown().consume()
                    tap()
                    do {
                        val event = awaitPointerEvent()
                        event.changes.forEach { it.consume() }
                    } while (event.changes.any { it.pressed })
                }
            },
        )
    }
}

/** 放在窗口左上角 */
private object WindowOrigin : PopupPositionProvider {
    override fun calculatePosition(anchorBounds: IntRect, windowSize: IntSize, layoutDirection: LayoutDirection, popupContentSize: IntSize): IntOffset = IntOffset.Zero
}

/** 菜单里两组之间的色带，照苹果的菜单：比细线醒目，一眼看出是两组 */
private val GROUP_GAP = 6.dp

/** 弹出菜单，app 里的弹出菜单都用它：点外面、按返回只关菜单；在正打字的地方弹出时 keepKeyboard 传 true，菜单不抢焦点、键盘不收起 */
@Composable
fun PopupMenu(expanded: Boolean, onDismiss: () -> Unit, keepKeyboard: Boolean = false, content: @Composable ColumnScope.() -> Unit) {
    if (keepKeyboard && expanded) OutsideTapCatcher(onDismiss)
    // 不抢焦点的菜单收不到返回键，由这里先接住
    BackHandler(enabled = keepKeyboard && expanded, onBack = onDismiss)
    DropdownMenu(
        expanded = expanded,
        onDismissRequest = onDismiss,
        modifier = Modifier.widthIn(min = MENU_MIN_WIDTH),
        shape = MENU_SHAPE,
        containerColor = MaterialTheme.colorScheme.menuSurface,
        tonalElevation = 0.dp,
        shadowElevation = MENU_SHADOW,
        properties = PopupProperties(focusable = !keepKeyboard),
    ) {
        CompositionLocalProvider(LocalMenuDismiss provides onDismiss) { content() }
    }
}

/** 关掉现在开着的这个菜单，[PopupMenu] 给里面的 [PopupMenuItem] 用 */
private val LocalMenuDismiss = staticCompositionLocalOf { {} }

/**
 * 菜单里的一项，点了先关掉菜单再做 onClick，换成下一级的（opensLevel）和 closes 为 false 的（比如换一个勾）菜单留着：icon 不为 null 时前面一个图标（iconTint 给了颜色就用它）；checked 为 true 时后面打一个主题色的勾，为 false 时留着勾的位置不画，为 null 时没有勾；
 * opensLevel 为 true 时最后一个向右的箭头，表示点了换成下一级；destructive 用红色；enabled 为 false 时变淡、点了没反应，unavailable 为 true 时变淡但还能点，由 onClick 说明为什么不能用
 */
@Composable
fun PopupMenuItem(
    text: String,
    icon: Painter? = null,
    iconTint: Color = Color.Unspecified,
    checked: Boolean? = null,
    destructive: Boolean = false,
    enabled: Boolean = true,
    unavailable: Boolean = false,
    opensLevel: Boolean = false,
    closes: Boolean = !opensLevel,
    onClick: () -> Unit,
) {
    val scheme = MaterialTheme.colorScheme
    val dismiss = LocalMenuDismiss.current
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = ITEM_HEIGHT)
            .alpha(if (enabled && !unavailable) 1f else DISABLED_ALPHA)
            .clickable(enabled = enabled, role = Role.Button) {
                if (closes) dismiss()
                onClick()
            }
            .padding(horizontal = ITEM_PADDING),
        horizontalArrangement = Arrangement.spacedBy(ITEM_GAP),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        icon?.let {
            val tint = when {
                destructive -> scheme.destructive
                iconTint != Color.Unspecified -> iconTint
                else -> scheme.onSurfaceVariant
            }
            Icon(it, contentDescription = null, tint = tint, modifier = Modifier.size(ITEM_ICON))
        }
        Text(text, style = MaterialTheme.typography.bodyLarge, color = if (destructive) scheme.destructive else scheme.onSurface, modifier = Modifier.weight(1f))
        when (checked) {
            true -> Icon(Icons.Filled.Check, contentDescription = "已选", tint = scheme.primary, modifier = Modifier.size(CHECK_ICON))
            false -> Spacer(Modifier.size(CHECK_ICON))
            null -> Unit
        }
        if (opensLevel) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = scheme.onSurfaceVariant, modifier = Modifier.size(LEVEL_ARROW))
    }
}

/** 菜单下一级最上面的一行：向左的箭头和上一级那一项的名字，点了退回上一级 */
@Composable
fun PopupMenuBack(title: String, onClick: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = ITEM_HEIGHT)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(start = ITEM_PADDING / 2, end = ITEM_PADDING),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowLeft, contentDescription = "返回", tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(CHECK_ICON))
        Text(title, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurface)
    }
}

/** 菜单里把两组隔开的一条色带 */
@Composable
fun PopupMenuGap() {
    Box(Modifier.fillMaxWidth().padding(vertical = 4.dp).height(GROUP_GAP).background(MaterialTheme.colorScheme.sectionBand))
}

/** 顶栏右上角的"更多"：横着的三个点，点开是 [PopupMenu]，items 是里面的 [PopupMenuItem] */
@Composable
fun MoreMenu(tint: Color = LocalContentColor.current, items: @Composable ColumnScope.() -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        PlainIconButton(onClick = { open = true }) { Icon(painterResource(R.drawable.ic_more_horiz), contentDescription = "更多", tint = tint) }
        PopupMenu(expanded = open, onDismiss = { open = false }, content = items)
    }
}
