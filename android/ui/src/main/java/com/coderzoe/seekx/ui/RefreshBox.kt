@file:OptIn(ExperimentalMaterial3Api::class)

package com.coderzoe.seekx.ui

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.pulltorefresh.pullToRefresh
import androidx.compose.material3.pulltorefresh.rememberPullToRefreshState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.first

/** 拉多远松手算刷新，也是刷新时内容停在多低：正好露出放圆弧的那一块 */
private val THRESHOLD = 64.dp
private val ARC_SIZE = 24.dp

/** 拉够了时圆弧画到一圈的几成：差一小截没合上，再往下拉也不会合上 */
private const val FULL_PULL_ARC = 0.9f

/** 从没拉到拉够，圆弧跟着手转过多少度，看得出在动 */
private const val PULL_TURN = 180f

/** 松手后跟手的圆弧淡出、转圈淡入：和组件库下拉刷新的一样，不回弹的弹簧，约 0.15 秒 */
private val SPIN_FADE = spring<Float>(stiffness = 1600f)

/** 刷新完圆弧长成一整圈用多久：从最短的一成圈长满用 0.3 秒，缺口小的按比例缩短 */
private const val CLOSE_MS = 300f

/** 下拉刷新的圆弧走到了哪一步 */
private enum class SpinStage {
    /** 没在刷新：显示跟手拉出来的圆弧 */
    Off,

    /** 刷新中：转圈 */
    Spinning,

    /** 刷新完了，圆弧正长成一整圈：合上之前内容不收回去 */
    Closing,

    /** 合上了：内容收回去，整圈跟着缩小，完全收回去后回到 Off */
    Closed,
}

/** 能下拉刷新的一块：往下拉时内容跟着手指往下挪，露出上面的细线圆弧，圆弧一点点画出来，拉够了松手换成转圈，刷新完圆弧长成一整圈、合上，内容再收回去；拉的手势和回弹交给组件库；indicatorTop 是内容最上面被别的东西压住多高，color 是圆弧的颜色 */
@Composable
fun RefreshBox(
    refreshing: Boolean,
    onRefresh: () -> Unit,
    modifier: Modifier = Modifier,
    indicatorTop: Dp = 0.dp,
    color: Color = MaterialTheme.colorScheme.primary,
    content: @Composable BoxScope.() -> Unit,
) {
    val state = rememberPullToRefreshState()
    var stage by remember { mutableStateOf(SpinStage.Off) }
    LaunchedEffect(refreshing) {
        if (refreshing) {
            stage = SpinStage.Spinning
        } else if (stage == SpinStage.Spinning) {
            stage = SpinStage.Closing
        }
    }
    LaunchedEffect(stage) {
        if (stage == SpinStage.Closed) {
            snapshotFlow { state.distanceFraction }.first { it == 0f }
            stage = SpinStage.Off
        }
    }
    val holding = stage == SpinStage.Spinning || stage == SpinStage.Closing
    Box(modifier.clipToBounds().pullToRefresh(holding, state, threshold = THRESHOLD, onRefresh = onRefresh)) {
        Box(Modifier.fillMaxSize().graphicsLayer { translationY = state.distanceFraction * THRESHOLD.toPx() }, content = content)
        Crossfade(
            targetState = stage != SpinStage.Off,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .size(ARC_SIZE)
                .graphicsLayer {
                    val opened = state.distanceFraction.coerceIn(0f, 1f)
                    translationY = indicatorTop.toPx() + (opened * THRESHOLD.toPx() - size.height) / 2
                    scaleX = opened
                    scaleY = opened
                    alpha = opened
                },
            animationSpec = SPIN_FADE,
            label = "refresh",
        ) { spin ->
            if (spin) {
                RefreshSpinner(closing = stage >= SpinStage.Closing, onClosed = { stage = SpinStage.Closed }, color = color)
            } else {
                PullArc(pulled = { state.distanceFraction }, color = color)
            }
        }
    }
}

/** 跟手拉出来的圆弧：按拉出来的几成（pulled，拉够是 1）从正上方顺时针画出来，并跟着手转 */
@Composable
private fun PullArc(pulled: () -> Float, color: Color) {
    Canvas(Modifier.fillMaxSize()) {
        val share = pulled().coerceIn(0f, 1f)
        arc(color, share * PULL_TURN - 90f, share * FULL_PULL_ARC)
    }
}

/** 刷新时的转圈：closing 以后圆弧从当时的长度长成一整圈，合上时调 onClosed，之后一直是整圈 */
@Composable
private fun RefreshSpinner(closing: Boolean, onClosed: () -> Unit, color: Color) {
    val clock = rememberSpinClock()
    var ring by remember { mutableStateOf<RingClose?>(null) }
    LaunchedEffect(closing) {
        ring = null
        if (closing) {
            val closingRing = RingClose(clock.longValue, spinSweep(clock.longValue))
            ring = closingRing
            snapshotFlow { clock.longValue }.first { closingRing.closed(it) }
            onClosed()
        }
    }
    Canvas(Modifier.fillMaxSize()) {
        val ms = clock.longValue
        arc(color, spinTurn(ms), ring?.share(ms) ?: spinSweep(ms))
    }
}

/** 刷新完圆弧长成一整圈：从 at 毫秒时的长度 from 起长，缺口越小越快长满 */
private class RingClose(private val at: Long, private val from: Float) {
    private val duration = CLOSE_MS * (1 - from) / (1 - SPIN_SHORTEST)

    fun share(ms: Long): Float = from + (1 - from) * FastOutSlowInEasing.transform(((ms - at) / duration).coerceIn(0f, 1f))

    fun closed(ms: Long): Boolean = ms - at >= duration
}
