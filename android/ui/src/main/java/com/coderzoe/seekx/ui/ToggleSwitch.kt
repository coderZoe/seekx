package com.coderzoe.seekx.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp

/** 开关的大小：照苹果的开关小一号，和 14～15 号字的设置行比例协调 */
private val TRACK_WIDTH = 44.dp
private val TRACK_HEIGHT = 26.dp
private val KNOB = 22.dp
private val KNOB_INSET = 2.dp
private val KNOB_SHADOW = 2.dp

/** 一行里的字和开关隔多远 */
private val ROW_GAP = 12.dp

/** 按住时圆钮朝另一头拉长多少，和苹果一样 */
private val KNOB_STRETCH = 6.dp

private const val SLIDE_MS = 280
private const val TRACK_FADE_MS = 250
private const val STRETCH_MS = 150

/** 圆钮滑过去先快后慢 */
private val SLIDE_EASING = CubicBezierEasing(0.3f, 0.7f, 0.4f, 1f)

/** 整行能点的开关：左边是 content，右边是开关，按住这一行时圆钮朝另一头拉长；modifier 定这一行多大，padding 是行里的留白 */
@Composable
fun ToggleRow(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    padding: PaddingValues = PaddingValues(0.dp),
    content: @Composable RowScope.() -> Unit,
) {
    val press = remember { MutableInteractionSource() }
    Row(
        modifier.toggleable(checked, press, LocalIndication.current, role = Role.Switch, onValueChange = onCheckedChange).padding(padding),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(ROW_GAP),
    ) {
        content()
        ToggleSwitch(checked, press)
    }
}

/** 开关：照苹果的样子小一号，关着是浅灰实心的底，开着整个变成主色，白色圆钮滑过去；interactionSource 是整行的，按住时圆钮拉长 */
@Composable
private fun ToggleSwitch(checked: Boolean, interactionSource: InteractionSource) {
    val scheme = MaterialTheme.colorScheme
    val pressed by interactionSource.collectIsPressedAsState()
    val position by animateFloatAsState(if (checked) 1f else 0f, tween(SLIDE_MS, easing = SLIDE_EASING), label = "switch")
    val stretch by animateDpAsState(if (pressed) KNOB_STRETCH else 0.dp, tween(STRETCH_MS), label = "switch stretch")
    val track by animateColorAsState(if (checked) scheme.switchOn else scheme.controlTrack, tween(TRACK_FADE_MS), label = "switch track")
    Box(Modifier.size(TRACK_WIDTH, TRACK_HEIGHT).background(track, CircleShape)) {
        Box(
            Modifier
                .offset { IntOffset((KNOB_INSET + (TRACK_WIDTH - KNOB - stretch - KNOB_INSET * 2) * position).roundToPx(), KNOB_INSET.roundToPx()) }
                .size(KNOB + stretch, KNOB)
                .shadow(KNOB_SHADOW, CircleShape)
                .background(scheme.switchKnob, CircleShape),
        )
    }
}
