package com.coderzoe.seekx.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput

private const val COVER_MS = 220

/** 被盖住、暂时不能点的一块内容：active 时整块盖上不透明的 cover（传页面的底色），挡住下面所有的点按和滑动，点它调 onDismiss；出现和收起都渐变 */
@Composable
fun Covered(active: Boolean, onDismiss: () -> Unit, cover: Color, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val shown by animateFloatAsState(if (active) 1f else 0f, tween(COVER_MS), label = "cover")
    val dismiss by rememberUpdatedState(onDismiss)
    Box(modifier) {
        content()
        if (shown > 0f) {
            Box(
                Modifier
                    .fillMaxSize()
                    .alpha(shown)
                    .background(cover)
                    .pointerInput(Unit) { detectTapGestures { dismiss() } },
            )
        }
    }
}
