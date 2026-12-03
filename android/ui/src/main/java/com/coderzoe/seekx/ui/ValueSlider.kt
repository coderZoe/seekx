@file:OptIn(ExperimentalMaterial3Api::class)

package com.coderzoe.seekx.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsDraggedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.unit.dp

private val THUMB = 20.dp
private val TRACK = 4.dp

/** 按住或拖动时圆钮外面那一圈淡色伸出去多少 */
private val HALO = 9.dp
private const val HALO_MS = 150

/** 滑杆：细轨道，走过的部分是主色，主色的小圆钮，按住拖动时外面有一圈淡色；拖动、点一下跳过去、读屏交给组件库的滑杆，只换掉画出来的样子 */
@Composable
fun ValueSlider(value: Float, onValueChange: (Float) -> Unit, valueRange: ClosedFloatingPointRange<Float>, modifier: Modifier = Modifier) {
    val interaction = remember { MutableInteractionSource() }
    Slider(
        value = value,
        onValueChange = onValueChange,
        modifier = modifier,
        valueRange = valueRange,
        interactionSource = interaction,
        thumb = { SliderThumb(interaction) },
        track = { state -> SliderTrack(state.fraction) },
    )
}

@Composable
private fun SliderThumb(interaction: InteractionSource) {
    val scheme = MaterialTheme.colorScheme
    val pressed by interaction.collectIsPressedAsState()
    val dragged by interaction.collectIsDraggedAsState()
    val halo by animateFloatAsState(if (pressed || dragged) 1f else 0f, tween(HALO_MS), label = "slider halo")
    Canvas(Modifier.size(THUMB)) {
        drawCircle(scheme.sliderHalo, radius = size.minDimension / 2 + HALO.toPx(), alpha = halo)
        drawCircle(scheme.primary)
    }
}

/** 轨道：先画整条灰的，再从左边画到圆钮所在处的主色 */
@Composable
private fun SliderTrack(fraction: Float) {
    val scheme = MaterialTheme.colorScheme
    Canvas(Modifier.fillMaxWidth().height(TRACK)) {
        val y = size.height / 2
        drawLine(scheme.controlTrack, Offset(0f, y), Offset(size.width, y), strokeWidth = size.height, cap = StrokeCap.Round)
        drawLine(scheme.primary, Offset(0f, y), Offset(size.width * fraction, y), strokeWidth = size.height, cap = StrokeCap.Round)
    }
}

/** 圆钮在轨道上走到了几成，范围是空的时候算在最左边 */
private val SliderState.fraction: Float
    get() {
        val span = valueRange.endInclusive - valueRange.start
        return if (span > 0f) ((value - valueRange.start) / span).coerceIn(0f, 1f) else 0f
    }
