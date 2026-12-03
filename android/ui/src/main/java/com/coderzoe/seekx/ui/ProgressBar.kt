package com.coderzoe.seekx.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.height
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

private val BAR_HEIGHT = 6.dp

/** 进度条：圆头细条，浅灰底槽，走过的部分是 color；fraction 是 0 到 1，不是 0 但很小时至少画一个圆点 */
@Composable
fun ProgressBar(fraction: Float, modifier: Modifier = Modifier, color: Color = MaterialTheme.colorScheme.primary) {
    val scheme = MaterialTheme.colorScheme
    Canvas(modifier.height(BAR_HEIGHT)) {
        val radius = CornerRadius(size.height / 2)
        drawRoundRect(scheme.controlTrack, cornerRadius = radius)
        val filled = size.width * fraction.coerceIn(0f, 1f)
        if (filled > 0f) drawRoundRect(color, size = Size(maxOf(filled, size.height), size.height), cornerRadius = radius)
    }
}
