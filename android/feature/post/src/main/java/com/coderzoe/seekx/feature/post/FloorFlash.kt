package com.coderzoe.seekx.feature.post

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color

private const val FLASH_HOLD_MS = 400
private const val FLASH_FADE_MS = 1000

/** 跳转到达后楼层闪一下。透明度在绘制时读取，动画期间不触发重组 */
@Stable
internal class FloorFlash {
    var floor by mutableStateOf<Int?>(null)
        private set
    val alpha = Animatable(0f)

    suspend fun play(target: Int) {
        floor = target
        alpha.snapTo(1f)
        alpha.animateTo(0f, tween(FLASH_FADE_MS, delayMillis = FLASH_HOLD_MS))
        floor = null
    }
}

internal fun Modifier.flashing(id: FloorId, flash: FloorFlash, color: Color) = drawBehind {
    if (!id.hot && flash.floor == id.floor) drawRect(color, alpha = flash.alpha.value)
}
