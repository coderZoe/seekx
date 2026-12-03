package com.coderzoe.seekx.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.layout.onPlaced
import kotlinx.coroutines.delay

/** 闪一下：先亮着这么久，再这么久淡掉，合起来约 1 秒 */
private const val FLASH_HOLD_MS = 350
private const val FLASH_FADE_MS = 650

/** 设置搜索要闪一下的那一行：title 是它的标题；round 是第几次要它闪，同一页里又搜到同一行时加一，再闪一次 */
@Immutable
data class SettingFocusRequest(val title: String, val round: Int = 0)

private val LocalSettingFocus = staticCompositionLocalOf<SettingFocusRequest?> { null }

/** 设置搜索点进一页时，把要闪一下的那一行交给这一页里的设置行；request 为 null 时不闪 */
@Composable
fun SettingFocus(request: SettingFocusRequest?, content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalSettingFocus provides request, content = content)
}

/**
 * 设置行自己带着：[SettingFocus] 给的是标题为 title 的这一行时，排好后滚到看得见的地方，主色淡底亮一下再淡掉。
 * 每一次请求只闪一次，闪完才算闪过：页面推进来的动画结束时内容会挪一次位置，记住的亮度留着、闪到一半的被打断重来，
 * 这时还没闪完就从头再闪一遍；从后面的页面回来时已经闪过，不再闪
 */
@Composable
fun Modifier.settingFocus(title: String): Modifier {
    val request = LocalSettingFocus.current?.takeIf { it.title == title }
    var flashedRound by rememberSaveable(title) { mutableIntStateOf(-1) }
    var placed by remember { mutableStateOf(false) }
    val requester = remember { BringIntoViewRequester() }
    val glow = remember { Animatable(0f) }
    val color = MaterialTheme.colorScheme.settingFlash
    LaunchedEffect(request, placed) {
        if (request == null || !placed) return@LaunchedEffect
        if (request.round == flashedRound) {
            glow.snapTo(0f)
            return@LaunchedEffect
        }
        glow.snapTo(1f)
        requester.bringIntoView()
        delay(FLASH_HOLD_MS.toLong())
        glow.animateTo(0f, tween(FLASH_FADE_MS))
        flashedRound = request.round
    }
    if (request == null) return this
    return bringIntoViewRequester(requester)
        .onPlaced { placed = true }
        .drawBehind { drawRect(color, alpha = glow.value) }
}
