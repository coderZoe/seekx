package com.coderzoe.seekx.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier

/** 从底部升起的一层：visible 时升起，不 visible 时落下，时长和页面切换一样 */
@Composable
fun RisingLayer(visible: Boolean, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    AnimatedVisibility(
        visible = visible,
        modifier = modifier,
        enter = slideInVertically(tween(PAGE_TRANSITION_MS)) { it },
        exit = slideOutVertically(tween(PAGE_TRANSITION_MS)) { it },
    ) { content() }
}

/** 画 value 的升起层：value 不为 null 时升起，变成 null 时落下，落下的途中照旧画最后一份 */
@Composable
fun <T : Any> RisingLayer(value: T?, modifier: Modifier = Modifier, content: @Composable (T) -> Unit) {
    var last by remember { mutableStateOf(value) }
    if (value != null) SideEffect { last = value }
    val drawn = value ?: last
    RisingLayer(visible = value != null, modifier = modifier) { drawn?.let { content(it) } }
}
