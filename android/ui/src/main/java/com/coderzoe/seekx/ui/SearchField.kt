package com.coderzoe.seekx.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp

private val FIELD_HEIGHT = 38.dp
private val FIELD_SHAPE = RoundedCornerShape(10.dp)
private val SEARCH_ICON = 20.dp
private val CLEAR_TARGET = 36.dp
private val CLEAR_DOT = 18.dp
private val CLEAR_MARK = 12.dp

/** 离顶栏右边多远：顶栏的标题位置右边几乎贴着屏幕，框要和左边返回按钮外的留白差不多 */
private val BAR_END_GAP = 16.dp

/**
 * 顶栏里的搜索框，照苹果的搜索栏：圆角浅灰底，前面放大镜（给了 leading 就换成它），打了字后面出现清除按钮；按键盘上的搜索时收起键盘再调 onSearch，
 * focus 为 true 时出现就弹出键盘；顶栏是灰底时 container 传白色
 */
@Composable
fun SearchField(
    query: String,
    onQueryChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    focus: Boolean = true,
    container: Color = MaterialTheme.colorScheme.fill,
    leading: (@Composable () -> Unit)? = null,
    onSearch: () -> Unit = {},
) {
    val scheme = MaterialTheme.colorScheme
    val style = MaterialTheme.typography.bodyLarge
    val focusRequester = remember { FocusRequester() }
    val keyboard = LocalSoftwareKeyboardController.current
    BasicTextField(
        value = query,
        onValueChange = onQueryChange,
        singleLine = true,
        textStyle = style.copy(color = scheme.onSurface),
        cursorBrush = SolidColor(scheme.primary),
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        keyboardActions = KeyboardActions(
            onSearch = {
                keyboard?.hide()
                onSearch()
            },
        ),
        modifier = modifier.padding(end = BAR_END_GAP).fillMaxWidth().focusRequester(focusRequester),
        decorationBox = { field ->
            Row(
                Modifier.heightIn(min = FIELD_HEIGHT).clip(FIELD_SHAPE).background(container).padding(start = 11.dp, end = 1.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (leading != null) leading() else Icon(Icons.Filled.Search, contentDescription = null, tint = scheme.outline, modifier = Modifier.size(SEARCH_ICON))
                Box(Modifier.weight(1f).padding(horizontal = 8.dp)) {
                    if (query.isEmpty()) Text(placeholder, style = style, color = scheme.outline, maxLines = 1)
                    field()
                }
                if (query.isNotEmpty()) {
                    PlainIconButton(onClick = { onQueryChange("") }, modifier = Modifier.size(CLEAR_TARGET)) {
                        Box(Modifier.size(CLEAR_DOT).background(scheme.faintMark, CircleShape), contentAlignment = Alignment.Center) {
                            Icon(Icons.Filled.Close, contentDescription = "清除", tint = scheme.surface, modifier = Modifier.size(CLEAR_MARK))
                        }
                    }
                }
            }
        },
    )
    LaunchedEffect(focus) { if (focus) focusRequester.requestFocus() }
}

/** 按键盘上的搜索才提交的搜索框：自己记着打的字，提交去掉首尾空格后的文字，空的不提交。出现时就弹出键盘 */
@Composable
fun SearchField(placeholder: String, onSearch: (String) -> Unit, modifier: Modifier = Modifier) {
    var input by rememberSaveable { mutableStateOf("") }
    SearchField(input, { input = it }, placeholder, modifier, onSearch = { if (input.isNotBlank()) onSearch(input.trim()) })
}
