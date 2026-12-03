package com.coderzoe.seekx.ui

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.progressSemantics
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.LongState
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

private val SPINNER_SIZE = 22.dp
private val NOTE_SHAPE = RoundedCornerShape(8.dp)
private val END_RULE = 24.dp
private val NOTE_SPINNER_SIZE = 14.dp

/** 圆弧的线宽占它大小的几成：22 的转圈线宽 2.2，按钮里 16 的线宽 1.6。下拉刷新的圆弧也按它画，粗细一样 */
private const val ARC_STROKE = 0.1f

/* 转圈的转法，照组件库 1.4.0 的转圈：6 秒一轮，匀速转 1080 度，每 1.5 秒再用 0.3 秒往前跳 90 度；圆弧前 3 秒从一成圈匀速长到 0.87 圈，后 3 秒缓下来缩回去 */
private const val SPIN_CYCLE_MS = 6_000L
private const val SPIN_CYCLE_TURN = 1080f
private const val SPIN_JUMP_EVERY_MS = 1_500L
private const val SPIN_JUMP_MS = 300f
private const val SPIN_JUMP = 90f
internal const val SPIN_SHORTEST = 0.1f
private const val SPIN_LONGEST = 0.87f
private val SpinShrinkEasing = CubicBezierEasing(0.2f, 0f, 0f, 1f)

/** 整页正在加载时中间那个转圈：主色的细线圆弧 */
@Composable
fun Spinner(modifier: Modifier = Modifier) {
    ArcSpinner(SPINNER_SIZE, MaterialTheme.colorScheme.primary, modifier)
}

/** 加载中的转圈：一段圆头的细线圆弧转着，一伸一缩；单独转的用主色，跟在字旁边的用旁边那行字的颜色 */
@Composable
fun ArcSpinner(size: Dp, color: Color, modifier: Modifier = Modifier) {
    val clock = rememberSpinClock()
    Canvas(modifier.size(size).progressSemantics()) {
        val ms = clock.longValue
        arc(color, spinTurn(ms), spinSweep(ms))
    }
}

/** 转圈的钟：出现以后过了多少毫秒，每一帧走一次 */
@Composable
internal fun rememberSpinClock(): LongState {
    val clock = remember { mutableLongStateOf(0L) }
    LaunchedEffect(Unit) {
        val start = withFrameMillis { it }
        while (true) withFrameMillis { clock.longValue = it - start }
    }
    return clock
}

/** 转圈出现 ms 毫秒时圆弧的起点转到了哪：从三点钟方向起顺时针的度数 */
internal fun spinTurn(ms: Long): Float {
    val t = ms % SPIN_CYCLE_MS
    val jumps = (t / SPIN_JUMP_EVERY_MS).coerceAtMost(3)
    val jumping = ((t - jumps * SPIN_JUMP_EVERY_MS) / SPIN_JUMP_MS).coerceAtMost(1f)
    return SPIN_CYCLE_TURN * t / SPIN_CYCLE_MS + (jumps + jumping) * SPIN_JUMP
}

/** 转圈出现 ms 毫秒时圆弧有一圈的几成长 */
internal fun spinSweep(ms: Long): Float {
    val half = SPIN_CYCLE_MS / 2
    val t = ms % SPIN_CYCLE_MS
    return if (t < half) {
        SPIN_SHORTEST + (SPIN_LONGEST - SPIN_SHORTEST) * t / half
    } else {
        SPIN_LONGEST - (SPIN_LONGEST - SPIN_SHORTEST) * SpinShrinkEasing.transform((t - half).toFloat() / half)
    }
}

/** 从 startAngle（三点钟方向起顺时针的度数）起，顺时针画一圈的 share 成，圆头，线宽按大小算 */
internal fun DrawScope.arc(color: Color, startAngle: Float, share: Float) {
    val width = size.minDimension * ARC_STROKE
    drawArc(
        color = color,
        startAngle = startAngle,
        sweepAngle = share * 360f,
        useCenter = false,
        topLeft = Offset(width / 2, width / 2),
        size = Size(size.width - width, size.height - width),
        style = Stroke(width, cap = StrokeCap.Round),
    )
}

/** 一行"正在做什么"：一个小圈，后面一行灰色小字 */
@Composable
fun ProgressNote(text: String, modifier: Modifier = Modifier) {
    val color = MaterialTheme.colorScheme.outline
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        ArcSpinner(NOTE_SPINNER_SIZE, color)
        Text(text, style = MaterialTheme.typography.bodySmall, color = color)
    }
}

/** 列表边上正在取更多内容："正在加载…"，在给的宽度里居中 */
@Composable
fun ListLoading(modifier: Modifier = Modifier) {
    Box(modifier.padding(vertical = 8.dp), contentAlignment = Alignment.Center) { ProgressNote("正在加载…") }
}

/** 列表的结尾：一行灰色小字，两边各一小段细线，在给的宽度里居中；onClick 不为 null 时这一行可以点 */
@Composable
fun ListEnd(text: String, modifier: Modifier = Modifier, onClick: (() -> Unit)? = null) {
    val scheme = MaterialTheme.colorScheme
    Row(
        modifier
            .then(if (onClick != null) Modifier.clickable(interactionSource = null, indication = PlainPress, onClick = onClick) else Modifier)
            .padding(vertical = 8.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HorizontalDivider(Modifier.width(END_RULE), color = scheme.hairline)
        Text(text, style = MaterialTheme.typography.bodySmall, color = scheme.outline, modifier = Modifier.padding(horizontal = 12.dp))
        HorizontalDivider(Modifier.width(END_RULE), color = scheme.hairline)
    }
}

/** 列表里的一行灰色小字；action 不为 null 时后面跟一个强调色的操作，整行都能点 */
@Composable
fun ListNote(text: String, modifier: Modifier = Modifier, action: String? = null, onAction: () -> Unit = {}) {
    val scheme = MaterialTheme.colorScheme
    Text(
        text = buildAnnotatedString {
            append(text)
            if (action != null) {
                append(" · ")
                withStyle(SpanStyle(color = scheme.primary)) { append(action) }
            }
        },
        style = MaterialTheme.typography.bodySmall,
        color = scheme.onSurfaceVariant,
        textAlign = TextAlign.Center,
        modifier = modifier
            .clip(NOTE_SHAPE)
            .then(if (action != null) Modifier.clickable(onClick = onAction) else Modifier)
            .padding(horizontal = 12.dp, vertical = 8.dp),
    )
}
