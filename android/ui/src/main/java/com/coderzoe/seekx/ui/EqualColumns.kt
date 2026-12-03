package com.coderzoe.seekx.ui

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp

/** 一组等宽的格子，占满可用的宽度：先试排成一排，有格子里的内容放不进平分后的宽度时减少每排的个数（只取能整除的个数），同一排的格子一样高；separators 里第 i 个放在第 i 格和下一格之间的空隙正中，两格不在同一排时不放 */
@Composable
fun EqualColumns(spacing: Dp, modifier: Modifier = Modifier, separators: @Composable () -> Unit = {}, content: @Composable () -> Unit) {
    Layout(listOf(content, separators), modifier) { (cells, lines), constraints ->
        val width = constraints.maxWidth
        if (cells.isEmpty()) return@Layout layout(width, 0) {}
        val gap = spacing.roundToPx()
        val shareOf = { columns: Int -> (width - gap * (columns - 1)) / columns }
        val columns = (cells.size downTo 2)
            .filter { cells.size % it == 0 }
            .firstOrNull { columns -> cells.all { it.fits(shareOf(columns)) } } ?: 1
        val share = shareOf(columns)
        val rows = cells.chunked(columns).mapIndexed { row, items ->
            val height = items.maxOf { it.minIntrinsicHeight(share) }
            val placeables = items.mapIndexed { index, cell ->
                val itemWidth = if (index == columns - 1) width - (share + gap) * index else share
                cell.measure(Constraints.fixed(itemWidth, height))
            }
            val between = (0 until items.lastIndex).mapNotNull { index ->
                lines.getOrNull(row * columns + index)?.let { index to it.measure(Constraints(maxHeight = height)) }
            }
            PlacedRow(placeables, between, height)
        }
        layout(width, rows.sumOf { it.height } + gap * rows.lastIndex) {
            var y = 0
            rows.forEach { row ->
                row.cells.forEachIndexed { index, placeable -> placeable.place((share + gap) * index, y) }
                row.separators.forEach { (index, line) ->
                    line.place((share + gap) * (index + 1) - (gap + line.width) / 2, y + (row.height - line.height) / 2)
                }
                y += row.height + gap
            }
        }
    }
}

/** 排好的一排：格子、格子之间的竖线（前一格的序号和竖线）、这一排的高度 */
private class PlacedRow(val cells: List<Placeable>, val separators: List<Pair<Int, Placeable>>, val height: Int)

private fun Measurable.fits(width: Int) = maxIntrinsicWidth(Constraints.Infinity) <= width
