package com.coderzoe.seekx.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.MutatorMutex
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.contextmenu.data.TextContextMenuItem
import androidx.compose.foundation.text.contextmenu.data.TextContextMenuKeys
import androidx.compose.foundation.text.contextmenu.data.TextContextMenuSession
import androidx.compose.foundation.text.contextmenu.provider.LocalTextContextMenuToolbarProvider
import androidx.compose.foundation.text.contextmenu.provider.TextContextMenuDataProvider
import androidx.compose.foundation.text.contextmenu.provider.TextContextMenuProvider
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import kotlin.math.roundToInt
import kotlinx.coroutines.CompletableDeferred

/** app 给输入框换上的剪切、复制，用在组件库自带的那两项不合用的地方，按钮条把它们当剪切、复制显示 */
object TextMenuKeys {
    val Cut = Any()
    val Copy = Any()
}

/** 输入框的按钮条里有的几项，按这个顺序排，别的项不放 */
private val TEXT_MENU: List<Pair<Set<Any>, String>> = listOf(
    setOf(TextContextMenuKeys.CutKey, TextMenuKeys.Cut) to "剪切",
    setOf(TextContextMenuKeys.CopyKey, TextMenuKeys.Copy) to "复制",
    setOf(TextContextMenuKeys.PasteKey) to "粘贴",
    setOf(TextContextMenuKeys.SelectAllKey) to "全选",
)

/** 按钮条和选中的字隔开多远；放到下面时多让出拖动把手的高度 */
private val MENU_GAP = 10.dp
private val HANDLE_ROOM = 24.dp

/** 按钮条离屏幕左右边最近多远 */
private val MENU_MARGIN = 12.dp

/** 输入框里长按时，上方弹出 app 自己的一排按钮：剪切、复制、粘贴、全选里能用的几项；正文的选字（[SelectableArea]）用同一个按钮条 */
@Composable
internal fun ProvideTextMenu(content: @Composable () -> Unit) {
    val menu = remember { TextMenu() }
    val area = remember { AreaRef() }
    CompositionLocalProvider(
        LocalTextSelectionColors provides MaterialTheme.colorScheme.selectionColors(),
        LocalTextContextMenuToolbarProvider provides menu,
    ) {
        Box(Modifier.onGloballyPositioned { area.coordinates = it }, propagateMinConstraints = true) {
            content()
            menu.shown?.let { shown -> TextMenuBar(shown.session, shown.data) { checkNotNull(area.coordinates) } }
        }
    }
}

/** 按钮条量位置时的参照：整个 app 的区域 */
private class AreaRef {
    var coordinates: LayoutCoordinates? = null
}

/** 组件库要弹按钮条时交给它：同一时间只弹一个，新的来了旧的收起；按了按钮或者组件库不要了就收起 */
private class TextMenu : TextContextMenuProvider {
    class Shown(val session: TextContextMenuSession, val data: TextContextMenuDataProvider)

    private val showing = MutatorMutex()

    var shown by mutableStateOf<Shown?>(null)
        private set

    override suspend fun showTextContextMenu(dataProvider: TextContextMenuDataProvider) = showing.mutate {
        val closed = CompletableDeferred<Unit>()
        val session = object : TextContextMenuSession {
            override fun close() {
                closed.complete(Unit)
            }
        }
        val current = Shown(session, dataProvider)
        shown = current
        try {
            closed.await()
        } finally {
            if (shown === current) shown = null
        }
    }
}

/** 输入框里的按钮条：组件库给的几项里留下认得的，按 [TEXT_MENU] 的顺序排 */
@Composable
private fun TextMenuBar(session: TextContextMenuSession, data: TextContextMenuDataProvider, anchor: () -> LayoutCoordinates) {
    val items = data.data().components.filterIsInstance<TextContextMenuItem>()
    val actions = TEXT_MENU.mapNotNull { (keys, label) ->
        items.firstOrNull { it.key in keys }?.let { item -> TextMenuAction(label) { item.onClick(session) } }
    }
    if (actions.isNotEmpty()) BackHandler(onBack = session::close)
    TextMenuPopup(data.contentBounds(anchor()), actions)
}

/** 按钮条里的一项 */
class TextMenuAction(val label: String, val onClick: () -> Unit)

/**
 * 在 bounds 正上方居中弹出按钮条，上面放不下时放到下面，左右不出屏幕；浅色模式是深色胶囊，深色模式反过来；onDismiss 不为 null 时点按钮条外面就调它。
 * 按钮条不抢焦点、收不到返回键：用它的地方在按钮条开着时自己接住返回键，先把它收起
 */
@Composable
internal fun TextMenuPopup(bounds: Rect, actions: List<TextMenuAction>, onDismiss: (() -> Unit)? = null) {
    if (actions.isEmpty()) return
    val density = LocalDensity.current
    val top = WindowInsets.safeDrawing.getTop(density)
    val position = remember(bounds, top, density) {
        with(density) { TextMenuPosition(bounds, top, MENU_GAP.roundToPx(), HANDLE_ROOM.roundToPx(), MENU_MARGIN.roundToPx()) }
    }
    val scheme = MaterialTheme.colorScheme
    Popup(popupPositionProvider = position, onDismissRequest = onDismiss, properties = PopupProperties(focusable = false, dismissOnClickOutside = onDismiss != null)) {
        Row(
            Modifier.height(IntrinsicSize.Min).shadow(6.dp, CircleShape).background(scheme.textMenuSurface, CircleShape),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            CompositionLocalProvider(LocalContentColor provides scheme.onTextMenu) {
                actions.forEachIndexed { index, action ->
                    if (index > 0) Box(Modifier.width(1.dp).fillMaxHeight().padding(vertical = 10.dp).background(scheme.textMenuDivider))
                    Text(
                        text = action.label,
                        style = MaterialTheme.typography.bodyMedium,
                        modifier = Modifier.clickable(onClick = action.onClick).padding(horizontal = 16.dp, vertical = 10.dp),
                    )
                }
            }
        }
    }
}

private class TextMenuPosition(private val bounds: Rect, private val top: Int, private val gap: Int, private val handleRoom: Int, private val margin: Int) :
    PopupPositionProvider {
    override fun calculatePosition(anchorBounds: IntRect, windowSize: IntSize, layoutDirection: LayoutDirection, popupContentSize: IntSize): IntOffset {
        val center = anchorBounds.left + bounds.center.x.roundToInt()
        val x = (center - popupContentSize.width / 2).coerceIn(margin, maxOf(margin, windowSize.width - popupContentSize.width - margin))
        val above = anchorBounds.top + bounds.top.roundToInt() - gap - popupContentSize.height
        val y = if (above >= top) above else anchorBounds.top + bounds.bottom.roundToInt() + gap + handleRoom
        return IntOffset(x, y)
    }
}
