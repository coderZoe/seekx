package com.coderzoe.seekx.ui

import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.unit.dp

private val SHORT_WINDOW_HEIGHT = 480.dp


/** 窗口高度不到 480dp（Material 的 compact 高度） */
@Composable
fun isShortWindow(): Boolean {
    val height = LocalWindowInfo.current.containerSize.height
    return with(LocalDensity.current) { height.toDp() } < SHORT_WINDOW_HEIGHT
}
