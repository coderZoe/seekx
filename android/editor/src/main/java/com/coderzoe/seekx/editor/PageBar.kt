package com.coderzoe.seekx.editor

import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalMinimumInteractiveComponentSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.TOP_BAR_HEIGHT
import com.coderzoe.seekx.ui.TopBar

/** 顶栏的标题离左边关闭按钮多远 */
private val TITLE_START = 4.dp

/** 编辑面板和投票页共用的顶栏（[TopBar]）：左边关闭和标题，右边这一页的操作，下面一直有细线；tools 不为 null 时（窗口矮）标题后面跟着工具；color 是顶栏的底，height 是顶栏的高度 */
@Composable
internal fun PageBar(
    title: String,
    onClose: () -> Unit,
    tools: (@Composable () -> Unit)? = null,
    color: Color = MaterialTheme.colorScheme.surface,
    height: Dp = TOP_BAR_HEIGHT,
    actions: @Composable RowScope.() -> Unit,
) = CompositionLocalProvider(LocalMinimumInteractiveComponentSize provides Dp.Unspecified) {
    TopBar(
        title = { Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(start = TITLE_START)) },
        navigation = { PlainIconButton(onClick = onClose) { Icon(Icons.Filled.Close, contentDescription = "关闭") } },
        actions = actions,
        tools = tools,
        centered = false,
        lined = true,
        color = color,
        height = height,
    )
}
