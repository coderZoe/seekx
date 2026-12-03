package com.coderzoe.seekx.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp

/** 一列数字（比如名次）的宽度：0 到 largest 之间的数用 style 写出来都放得下，每一行都用这个宽度，这一列就上下对齐；字号变大时跟着变宽 */
@Composable
fun rememberNumberWidth(largest: Int, style: TextStyle): Dp {
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    return remember(largest, style, density) {
        val digits = largest.toString().length
        val widest = ('0'..'9').maxOf { digit -> measurer.measure(digit.toString().repeat(digits), style, maxLines = 1).size.width }
        with(density) { widest.toDp() }
    }
}
