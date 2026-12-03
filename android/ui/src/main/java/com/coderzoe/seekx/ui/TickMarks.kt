package com.coderzoe.seekx.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

private val BOX = 20.dp
private val BOX_CORNER = 6.dp
private val CIRCLE = 22.dp
private val RING = 1.5.dp
private val TICK = 14.dp

/** 勾的线宽占勾所在方块边长的比例：边长 24 时线宽 3 */
private const val TICK_STROKE = 3f / 24f
private const val TICK_MS = 150

/** 整行能点的勾选里方框和字隔多远 */
private val TICK_ROW_GAP = 8.dp

/** 勾出现时从这么大放大到原样 */
private const val TICK_START_SCALE = 0.6f

/** 整行能点的勾选：左边是方框，右边是 content，按下时和别的整行能点的一样底色深一档 */
@Composable
fun TickRow(checked: Boolean, onCheckedChange: (Boolean) -> Unit, modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) {
    Row(
        modifier.toggleable(checked, role = Role.Checkbox, onValueChange = onCheckedChange),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(TICK_ROW_GAP),
    ) {
        TickBox(checked)
        content()
    }
}

/** 方框打勾：每一项各自勾上、勾掉，只画样子，点击交给整行 */
@Composable
fun TickBox(checked: Boolean, modifier: Modifier = Modifier, enabled: Boolean = true) =
    TickMark(checked, RoundedCornerShape(BOX_CORNER), BOX, enabled, modifier)

/** 圆圈打勾：几项里只能选一个，和 [TickBox] 只差形状 */
@Composable
fun TickCircle(selected: Boolean, modifier: Modifier = Modifier, enabled: Boolean = true) =
    TickMark(selected, CircleShape, CIRCLE, enabled, modifier)

/** 没选时是一圈细灰线，选中时是主色实心加白勾，勾从小放大着出现；不能点时整个变淡 */
@Composable
private fun TickMark(on: Boolean, shape: Shape, size: Dp, enabled: Boolean, modifier: Modifier) {
    val scheme = MaterialTheme.colorScheme
    val fill by animateColorAsState(if (on) scheme.primary else Color.Transparent, tween(TICK_MS), label = "tick fill")
    val ring by animateColorAsState(if (on) scheme.primary else scheme.faintMark, tween(TICK_MS), label = "tick ring")
    val shown by animateFloatAsState(if (on) 1f else 0f, tween(TICK_MS), label = "tick")
    val tick = scheme.onPrimary
    Box(
        modifier.size(size).alpha(if (enabled) 1f else DISABLED_ALPHA).border(RING, ring, shape).background(fill, shape),
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.size(TICK)) {
            scale(TICK_START_SCALE + (1 - TICK_START_SCALE) * shown) {
                val unit = this.size.width / 24f
                val path = Path().apply {
                    moveTo(5f * unit, 12.5f * unit)
                    lineTo(9.5f * unit, 17f * unit)
                    lineTo(19f * unit, 7.5f * unit)
                }
                drawPath(path, tick, alpha = shown, style = Stroke(this.size.width * TICK_STROKE, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
        }
    }
}
