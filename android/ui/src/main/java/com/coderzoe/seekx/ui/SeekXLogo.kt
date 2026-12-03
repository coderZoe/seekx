package com.coderzoe.seekx.ui

import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/* 标志的坐标：以脸的直径为 100、脸的圆心为原点，y 朝下 */

/** 画布：左右各留 66、上 100 下 56，放得下转动时往外的波纹和上下浮动 */
private const val VIEW_LEFT = 66f
private const val VIEW_TOP = 100f
private const val VIEW_WIDTH = 132f
private const val VIEW_HEIGHT = 156f

private const val FACE_RADIUS = 50f
private val LEFT_EYE = RoundRect(-27.1f, -23.4f, -12.5f, 3.6f, CornerRadius(7.3f))
private val RIGHT_EYE = RoundRect(12.5f, -23.4f, 27.1f, 3.6f, CornerRadius(7.3f))

/** 竹蜻蜓的轴，细杆从头顶 y=-50 连到这里 */
private const val HUB_Y = -67f
private const val HUB_RADIUS = 5.2f
private const val STEM_WIDTH = 5f
private const val BLADE_THICKNESS = 8.5f

/** 转动时叶尖走的椭圆：转到 45 度时正好落在标志上的 (±27, -67±9.5) */
private val BLADE_REACH_X = 27f * sqrt(2f)
private val BLADE_REACH_Y = 9.5f * sqrt(2f)
private const val REST_ANGLE = PI.toFloat() / 4

/** 两边的弧：圆心在轴上，半径 38.5 和 47.7，上下各伸到离轴 13 */
private val REST_ARCS = floatArrayOf(38.5f, 47.7f)
private const val ARC_REACH = 13f
private const val ARC_WIDTH = 4.6f

/** 转一下：1.8 秒转 4 圈，越转越慢，停在标志的样子 */
private const val SPIN_MS = 1800
private const val SPIN_TURNS = 4
private const val SPIN_DELAY_MS = 150L

/** 转的时候往外的波纹：从半径 40 走到 60，每道走完一程要转动时长的 0.55，两道相隔 0.28；上下张开的角度一样 */
private const val RIPPLE_FROM = 40f
private const val RIPPLE_TRAVEL = 20f
private const val RIPPLE_SPAN = 0.55f
private const val RIPPLE_GAP = 0.28f
private const val RIPPLE_OPENING = 0.32f
private const val RIPPLE_ALPHA = 0.95f

/** 标志上的两道弧在转动开头隐去、快停下时回来 */
private const val REST_FADE_OUT = 0.08f
private const val REST_FADE_IN = 0.78f

/** 停下以后脸轻轻上下浮：4.2 秒一个来回，上下各 2.6 */
private const val FLOAT_MS = 4200
private const val FLOAT_HEIGHT = 2.6f

/**
 * SeekX 的标志：站点的圆脸，头顶一个竹蜻蜓，两边各两道转动的弧。宽高比 132:156，按 modifier 给的大小放在正中。
 * animated 为 true 时一出现竹蜻蜓就转 4 圈慢慢停下，转的时候两边的弧变成一道道往外淡出的波纹，停下以后上下轻轻浮；点一下再转一次。手机关了动画时不动
 */
@Composable
fun SeekXLogo(modifier: Modifier = Modifier, animated: Boolean = true) {
    val scheme = MaterialTheme.colorScheme
    val ink = scheme.logoInk
    val arc = scheme.logoArc
    val context = LocalContext.current
    val moving = animated && remember(context) { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) > 0f }
    val spin = remember { Animatable(1f) }
    val scope = rememberCoroutineScope()
    suspend fun spinOnce() {
        spin.snapTo(0f)
        spin.animateTo(1f, tween(SPIN_MS, easing = LinearEasing))
    }
    LaunchedEffect(moving) {
        if (moving) {
            delay(SPIN_DELAY_MS)
            spinOnce()
        }
    }
    val lift = if (moving) {
        rememberInfiniteTransition(label = "logo float").animateFloat(0f, 1f, infiniteRepeatable(tween(FLOAT_MS, easing = LinearEasing)), label = "logo float")
    } else {
        null
    }
    Canvas(modifier.pointerInput(moving) { if (moving) detectTapGestures { scope.launch { spinOnce() } } }) {
        val y = lift?.let { FLOAT_HEIGHT * sin(2 * PI.toFloat() * it.value) } ?: 0f
        drawLogo(spin.value, y, ink, arc)
    }
}

/** 按转动进度 progress（0 到 1，1 是停着）画标志，整个往下挪 lift */
private fun DrawScope.drawLogo(progress: Float, lift: Float, ink: Color, arc: Color) {
    val scale = min(size.width / VIEW_WIDTH, size.height / VIEW_HEIGHT)
    val left = (size.width - VIEW_WIDTH * scale) / 2 + VIEW_LEFT * scale
    val top = (size.height - VIEW_HEIGHT * scale) / 2 + VIEW_TOP * scale
    withTransform({
        translate(left, top + lift * scale)
        scale(scale, scale, pivot = Offset.Zero)
    }) {
        val restAlpha = when {
            progress >= 1f -> 1f
            progress < REST_FADE_OUT -> 1f - progress / REST_FADE_OUT
            progress > REST_FADE_IN -> (progress - REST_FADE_IN) / (1f - REST_FADE_IN)
            else -> 0f
        }
        REST_ARCS.forEach { radius -> arcPair(radius, ARC_REACH, arc.copy(alpha = arc.alpha * restAlpha)) }
        if (progress < 1f) {
            repeat(2) { i ->
                val q = (progress - i * RIPPLE_GAP) / RIPPLE_SPAN
                if (q > 0f && q < 1f) {
                    val radius = RIPPLE_FROM + RIPPLE_TRAVEL * q
                    arcPair(radius, radius * RIPPLE_OPENING, arc.copy(alpha = arc.alpha * (1f - q) * RIPPLE_ALPHA))
                }
            }
        }
        drawLine(ink, Offset(0f, -FACE_RADIUS), Offset(0f, HUB_Y), STEM_WIDTH, StrokeCap.Round)
        val eased = 1f - (1f - progress).pow(3)
        val turn = REST_ANGLE - SPIN_TURNS * 2 * PI.toFloat() * (1f - eased)
        repeat(4) { k -> blade(turn + k * PI.toFloat() / 2, ink) }
        drawCircle(ink, HUB_RADIUS, Offset(0f, HUB_Y))
        drawPath(face, ink)
    }
}

/** 轴两边对称的一对弧，上下各伸到离轴 reach */
private fun DrawScope.arcPair(radius: Float, reach: Float, color: Color) {
    if (color.alpha <= 0f) return
    val opening = Math.toDegrees(asin((reach / radius).toDouble())).toFloat()
    val topLeft = Offset(-radius, HUB_Y - radius)
    val box = Size(radius * 2, radius * 2)
    val stroke = Stroke(ARC_WIDTH, cap = StrokeCap.Round)
    drawArc(color, -opening, opening * 2, useCenter = false, topLeft = topLeft, size = box, style = stroke)
    drawArc(color, 180f - opening, opening * 2, useCenter = false, topLeft = topLeft, size = box, style = stroke)
}

/** 一片桨叶：从轴伸到 angle 方向的叶尖的椭圆 */
private fun DrawScope.blade(angle: Float, ink: Color) {
    val tipX = BLADE_REACH_X * cos(angle)
    val tipY = BLADE_REACH_Y * sin(angle)
    val length = hypot(tipX, tipY)
    val center = Offset(tipX / 2, HUB_Y + tipY / 2)
    rotate(Math.toDegrees(atan2(tipY, tipX).toDouble()).toFloat(), pivot = center) {
        drawOval(ink, topLeft = Offset(center.x - length / 2, center.y - BLADE_THICKNESS / 2), size = Size(length, BLADE_THICKNESS))
    }
}

/** 圆脸，两只眼睛挖空 */
private val face = Path().apply {
    fillType = PathFillType.EvenOdd
    addOval(Rect(-FACE_RADIUS, -FACE_RADIUS, FACE_RADIUS, FACE_RADIUS))
    addRoundRect(LEFT_EYE)
    addRoundRect(RIGHT_EYE)
}
