package com.coderzoe.seekx.editor

import androidx.compose.foundation.text.contextmenu.builder.item
import androidx.compose.foundation.text.contextmenu.data.TextContextMenuItem
import androidx.compose.foundation.text.contextmenu.data.TextContextMenuKeys
import androidx.compose.foundation.text.contextmenu.modifier.appendTextContextMenuComponents
import androidx.compose.foundation.text.contextmenu.modifier.filterTextContextMenuComponents
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isAltPressed
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.text.TextRange
import com.coderzoe.seekx.ui.TextMenuKeys
import com.coderzoe.seekx.ui.rememberCopyText

/** 编辑框剪切、复制时交给剪贴板的是原文：按钮条、输入法和实体键盘发来的剪切、复制都由这里处理，copy 把文字放进剪贴板（[rememberCopyText]） */
internal fun Modifier.copiesRawText(text: TextFieldState, copy: (label: String, text: String) -> Unit): Modifier {
    /** 和组件库自带的一样：剪切删掉选中的字；按钮条里复制后取消选中、光标放在末尾，按键复制保留选中 */
    fun take(cut: Boolean, keepSelection: Boolean) {
        val range = text.selection
        if (range.collapsed) return
        copy("", text.text.substring(range.min, range.max))
        when {
            cut -> text.edit { replace(range.min, range.max, ""); selection = TextRange(range.min) }
            !keepSelection -> text.edit { selection = TextRange(range.max) }
        }
    }
    return this
        .filterTextContextMenuComponents { it !is TextContextMenuItem || (it.key != TextContextMenuKeys.CutKey && it.key != TextContextMenuKeys.CopyKey) }
        .appendTextContextMenuComponents {
            if (!text.selection.collapsed) {
                item(TextMenuKeys.Cut, "剪切") { take(cut = true, keepSelection = false); close() }
                item(TextMenuKeys.Copy, "复制") { take(cut = false, keepSelection = false); close() }
            }
        }
        .onPreviewKeyEvent { event ->
            val cut = event.clipboardCommand() ?: return@onPreviewKeyEvent false
            if (event.type == KeyEventType.KeyDown) take(cut, keepSelection = true)
            true
        }
}

/** 这个按键是不是剪切或复制：剪切返回 true，复制返回 false，都不是返回 null；认输入法发来的剪切键、复制键和实体键盘的 Ctrl+X、Ctrl+C、Ctrl+Insert */
private fun KeyEvent.clipboardCommand(): Boolean? {
    val ctrlOnly = isCtrlPressed && !isShiftPressed && !isAltPressed && !isMetaPressed
    val none = !isCtrlPressed && !isShiftPressed && !isAltPressed && !isMetaPressed
    return when {
        none && key == Key.Cut || ctrlOnly && key == Key.X -> true
        none && key == Key.Copy || ctrlOnly && (key == Key.C || key == Key.Insert || key == Key.NumPadInsert) -> false
        else -> null
    }
}
