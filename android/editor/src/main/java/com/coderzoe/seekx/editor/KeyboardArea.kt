package com.coderzoe.seekx.editor

import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imeAnimationTarget
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.first

/** 还没弹出过键盘时表情面板的高度 */
private val DEFAULT_PANEL_HEIGHT = 300.dp

/** 编辑器底部的键盘区：系统键盘或表情面板，导航栏也算在里面；表情面板和弹出过的键盘一样高，表情面板开着时键盘弹出来，面板收起 */
@Stable
internal class KeyboardArea(
    private val ime: WindowInsets,
    private val imeTarget: WindowInsets,
    private val navigation: WindowInsets,
    private val defaultPanelHeight: Int,
    stickers: Boolean,
    keyboardHeight: Int,
) {
    /** 表情面板开着 */
    var stickers by mutableStateOf(stickers)

    /** 键盘弹出过的高度，没弹出过时是 0 */
    var keyboardHeight by mutableIntStateOf(keyboardHeight)
        private set

    /** 表情面板的高度 */
    val panelHeight: Int get() = if (keyboardHeight > 0) keyboardHeight else defaultPanelHeight

    /** 现在占掉的高度，键盘弹出、收起的动画里每一帧都在变 */
    fun coveredNow(density: Density): Int = maxOf(ime.getBottom(density), navigation.getBottom(density), if (stickers) panelHeight else 0)

    /** 键盘动画结束后占掉的高度，动画一开始就是这个值 */
    fun coveredTarget(density: Density): Int = maxOf(imeTarget.getBottom(density), navigation.getBottom(density), if (stickers) panelHeight else 0)

    /** 记下每次键盘弹出的高度 */
    suspend fun learnKeyboardHeight(density: Density) {
        snapshotFlow { imeTarget.getBottom(density) }.collect { if (it > 0) keyboardHeight = it }
    }

    /** 表情面板打开后，等键盘先收起、再完整弹出，就收起面板 */
    suspend fun closeStickersOnKeyboard(density: Density) {
        snapshotFlow { ime.getBottom(density) }.first { it == 0 }
        snapshotFlow { ime.getBottom(density) to imeTarget.getBottom(density) }.first { (now, target) -> target > 0 && now >= target }
        stickers = false
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun rememberKeyboardArea(): KeyboardArea {
    val ime = WindowInsets.ime
    val imeTarget = WindowInsets.imeAnimationTarget
    val navigation = WindowInsets.navigationBars
    val density = LocalDensity.current
    val defaultPanelHeight = with(density) { DEFAULT_PANEL_HEIGHT.roundToPx() }
    fun area(stickers: Boolean, keyboardHeight: Int) = KeyboardArea(ime, imeTarget, navigation, defaultPanelHeight, stickers, keyboardHeight)
    val area = rememberSaveable(saver = Saver(save = { listOf(it.stickers, it.keyboardHeight) }, restore = { area(it[0] as Boolean, it[1] as Int) })) {
        area(stickers = false, keyboardHeight = 0)
    }
    LaunchedEffect(area) { area.learnKeyboardHeight(density) }
    LaunchedEffect(area, area.stickers) { if (area.stickers) area.closeStickersOnKeyboard(density) }
    return area
}
