package com.coderzoe.seekx.ui

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

private val TRACK_SHAPE = RoundedCornerShape(9.dp)
private val THUMB_SHAPE = RoundedCornerShape(7.dp)
private val THUMB_SHADOW = 1.dp
private val TRACK_PADDING = 2.dp
private val SEGMENT_PADDING_H = 11.dp
private val SEGMENT_PADDING_V = 5.dp

/** 选中块滑过去的弹簧：稍微有一点回弹，和 iPhone 的分段控件差不多快 */
private const val SLIDE_DAMPING = 0.82f

/** 几个选项里选一个，像 iPhone 的分段控件：选中的那一段浮起，换选项时这一块滑过去；每段一样宽，按最宽的选项加粗后算，给了最小宽度时各段平分 */
@Composable
fun <T> Segmented(options: List<T>, selected: T, label: (T) -> String, onSelect: (T) -> Unit, modifier: Modifier = Modifier) {
    val scheme = MaterialTheme.colorScheme
    val style = MaterialTheme.typography.labelLarge
    val density = LocalDensity.current
    val measurer = rememberTextMeasurer()
    val labels = options.map(label)
    val widest = remember(labels, style, density) {
        labels.maxOf { measurer.measure(it, style.copy(fontWeight = FontWeight.SemiBold), maxLines = 1).size.width }
    }
    val position by animateFloatAsState(
        targetValue = options.indexOf(selected).coerceAtLeast(0).toFloat(),
        animationSpec = spring(dampingRatio = SLIDE_DAMPING, stiffness = Spring.StiffnessMediumLow),
        label = "segment",
    )
    Layout(
        contents = listOf(
            { Box(Modifier.shadow(THUMB_SHADOW, THUMB_SHAPE).background(scheme.segmentThumb, THUMB_SHAPE)) },
            {
                options.forEachIndexed { index, option ->
                    val on = option == selected
                    Box(
                        Modifier
                            .clip(THUMB_SHAPE)
                            .selectable(selected = on, role = Role.Tab) { onSelect(option) }
                            .padding(vertical = SEGMENT_PADDING_V),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = labels[index],
                            style = style,
                            fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal,
                            color = if (on) scheme.onSurface else scheme.onSurfaceVariant,
                            maxLines = 1,
                        )
                    }
                }
            },
        ),
        modifier = modifier.clip(TRACK_SHAPE).background(scheme.segmentTrack).padding(TRACK_PADDING).selectableGroup(),
    ) { (thumbs, segments), constraints ->
        val segment = maxOf(widest + 2 * SEGMENT_PADDING_H.roundToPx(), constraints.minWidth / options.size)
        val placeables = segments.map { it.measure(Constraints(minWidth = segment, maxWidth = segment)) }
        val height = placeables.maxOf { it.height }
        val thumb = thumbs.single().measure(Constraints.fixed(segment, height))
        layout(segment * placeables.size, height) {
            thumb.place((position * segment).roundToInt(), 0)
            placeables.forEachIndexed { index, placeable -> placeable.place(segment * index, (height - placeable.height) / 2) }
        }
    }
}
