package com.coderzoe.seekx.editor

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.ui.text.TextRange
import com.coderzoe.seekx.core.AlertFold
import com.coderzoe.seekx.core.AlertKind
import com.coderzoe.seekx.core.EditorText
import com.coderzoe.seekx.core.Format
import com.coderzoe.seekx.core.NodeSeek

/** 按网页编辑器的规则改写输入框 */
internal fun TextFieldState.applyFormat(format: Format) = replaceWith(NodeSeek.format(current(), format))

/** 插入一个提示块，kind 是类型、fold 是能不能折叠 */
internal fun TextFieldState.insertAlert(kind: AlertKind, fold: AlertFold) = replaceWith(NodeSeek.alert(current(), kind, fold))

/** 在光标处插入一段内容 */
internal fun TextFieldState.insertSnippet(snippet: String) = replaceWith(NodeSeek.insert(current(), snippet))

private fun TextFieldState.current() = EditorText(text.toString(), selection.min, selection.max)

/** 只替换改动的那一段，输入法的状态和撤销记录都按一次小改动处理 */
private fun TextFieldState.replaceWith(next: EditorText) {
    edit {
        val old = toString()
        val new = next.text
        val shorter = minOf(old.length, new.length)
        var prefix = 0
        while (prefix < shorter && old[prefix] == new[prefix]) prefix++
        var suffix = 0
        while (suffix < shorter - prefix && old[old.length - 1 - suffix] == new[new.length - 1 - suffix]) suffix++
        replace(prefix, old.length - suffix, new.substring(prefix, new.length - suffix))
        selection = TextRange(next.start, next.end)
    }
}
