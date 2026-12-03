package com.coderzoe.seekx.ui

import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** 按钮里的小转圈默认多大，和按钮里的图标一样大 */
private val BUTTON_SPINNER_SIZE = 16.dp

/** 按钮在等站点回应时的小转圈，颜色跟着按钮的字。有图标的按钮把它放在图标的位置 */
@Composable
internal fun ButtonSpinner(size: Dp = BUTTON_SPINNER_SIZE) {
    ArcSpinner(size, LocalContentColor.current)
}
