package com.coderzoe.seekx.editor

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp

/** 编辑器的输入区：回复标记显示成胶囊、引用块显示成卡片（[markPlaceholders]、[MarkOverlays]），存的还是原文；postId 是草稿所在的帖子，只认指向它的标记，people 是名字对应的 uid，placeholder 是没写字时的提示，copy 把剪切、复制的原文放进剪贴板；放进外面的滚动区时 modifier 给它最矮多高，它按内容长高 */
@Composable
internal fun EditorInput(
    text: TextFieldState,
    postId: Long?,
    focus: FocusRequester,
    people: Map<String, Long>,
    placeholder: String,
    copy: (label: String, text: String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val style = MaterialTheme.typography.bodyLarge.copy(color = MaterialTheme.colorScheme.onSurface)
    val sizes = remember { mutableStateMapOf<String, IntSize>() }
    val measurer = rememberTextMeasurer()
    val metrics = remember(style, measurer) { measureMarks(measurer, style) }
    val shown by remember(text, postId, metrics) { derivedStateOf { shownMarks(text.text.toString(), postId, sizes, metrics) } }
    val placeholders = remember(postId, metrics) { markPlaceholders(postId, sizes, metrics) }
    var layout by remember { mutableStateOf<() -> TextLayoutResult?>({ null }) }
    val scroll = rememberScrollState()
    BasicTextField(
        state = text,
        outputTransformation = placeholders,
        textStyle = style,
        lineLimits = TextFieldLineLimits.MultiLine(),
        onTextLayout = { result -> layout = result },
        scrollState = scroll,
        cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
        modifier = modifier.copiesRawText(text, copy).focusRequester(focus).padding(16.dp),
        decorator = { field ->
            Box(Modifier.clipToBounds()) {
                if (text.text.isEmpty()) Text(placeholder, style = style.copy(color = MaterialTheme.colorScheme.outline))
                field()
                MarkOverlays(text, shown, sizes, layout, scroll, people)
            }
        },
    )
}
