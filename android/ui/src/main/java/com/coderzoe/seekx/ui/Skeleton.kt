package com.coderzoe.seekx.ui

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.FloatState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** 灰块变亮再变暗一次的时间 */
private const val PULSE_PERIOD_MS = 1600L

/** 灰块最暗时的不透明度 */
private const val PULSE_LOW = 0.45f

/** 灰块的颜色是当前文字颜色的淡色，浅色、深色和深色头部上都跟着变 */
private val BONE_SHAPE = RoundedCornerShape(5.dp)

/** 一行字的灰条上下各空出的高度，灰条比字矮一点才像一行字 */
private val LINE_INSET = 3.dp

private val LocalPulse = staticCompositionLocalOf<FloatState?> { null }

/** 还没取到内容时的占位区：里面的 [Bone] 按每一帧的时间一起缓慢地变亮变暗；active 变成 false 时停下，手机关掉动画时不动 */
@Composable
fun Skeleton(active: Boolean = true, content: @Composable () -> Unit) {
    val pulse = remember { mutableFloatStateOf(1f) }
    LaunchedEffect(pulse, active) {
        if (!active || coroutineContext[MotionDurationScale]?.scaleFactor == 0f) return@LaunchedEffect
        while (true) withFrameMillis { time -> pulse.floatValue = pulseAt(time) }
    }
    CompositionLocalProvider(LocalPulse provides pulse.takeIf { active }, content = content)
}

/** 一个灰块，大小由 modifier 决定。在 [Skeleton] 里跟着一起呼吸，呼吸时只重画，不重新排版 */
@Composable
fun Bone(modifier: Modifier, shape: Shape = BONE_SHAPE) {
    val color = bone(LocalContentColor.current)
    val pulse = LocalPulse.current
    Spacer(modifier.drawBehind { drawOutline(shape.createOutline(size, layoutDirection, this), color, alpha = pulse?.floatValue ?: 1f) })
}

/** 一行字的占位：和 style 的一行一样高，宽度由 modifier 决定，换成真的字时上下不跳 */
@Composable
fun TextBone(style: TextStyle, modifier: Modifier) {
    val height = with(LocalDensity.current) { style.lineHeight.toDp() }
    Bone(modifier.height(height).padding(vertical = LINE_INSET))
}

/** 头像的占位 */
@Composable
fun AvatarBone(size: Dp) {
    Bone(Modifier.size(size), CircleShape)
}

/** 往返一次的亮度：从 1 渐暗到 [PULSE_LOW] 再渐亮回来，两头慢中间快 */
private fun pulseAt(time: Long): Float {
    val phase = (time % PULSE_PERIOD_MS).toFloat() / PULSE_PERIOD_MS
    val dimming = FastOutSlowInEasing.transform(if (phase < 0.5f) phase * 2 else (1 - phase) * 2)
    return 1f - (1f - PULSE_LOW) * dimming
}
