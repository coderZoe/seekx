package com.coderzoe.seekx.ui

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** 一行分左右两部分：两边都按完整的宽度放得下时排成一行，放不下时右边换到下一行靠右；左边自己比一行还宽时才被压窄，右边总是完整显示 */
@Composable
fun SplitRow(
    modifier: Modifier = Modifier,
    gap: Dp = 8.dp,
    lineGap: Dp = 4.dp,
    leading: @Composable () -> Unit,
    trailing: @Composable () -> Unit,
) {
    Layout(listOf(leading, trailing), modifier) { (leadingParts, trailingParts), constraints ->
        val start = leadingParts.single()
        val end = trailingParts.single()
        val gapPx = gap.roundToPx()
        val startWidth = start.maxIntrinsicWidth(Constraints.Infinity)
        val endWidth = end.maxIntrinsicWidth(Constraints.Infinity)
        val width = if (constraints.hasBoundedWidth) constraints.maxWidth else startWidth + gapPx + endWidth
        if (startWidth + gapPx + endWidth <= width) {
            val right = end.measure(Constraints(maxWidth = width))
            val left = start.measure(Constraints(maxWidth = width - gapPx - right.width))
            val height = maxOf(left.height, right.height, constraints.minHeight)
            layout(width, height) {
                left.place(0, (height - left.height) / 2)
                right.place(width - right.width, (height - right.height) / 2)
            }
        } else {
            val left = start.measure(Constraints(maxWidth = width))
            val right = end.measure(Constraints(maxWidth = width))
            val top = left.height + lineGap.roundToPx()
            layout(width, maxOf(top + right.height, constraints.minHeight)) {
                left.place(0, 0)
                right.place(width - right.width, top)
            }
        }
    }
}
