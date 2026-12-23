package com.coderzoe.seekx.editor

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.SoftwareKeyboardController

/** 编辑面板现在在做什么：打字、选表情（表情面板占着键盘的位置）、看预览，三样之间怎么换都在这里；focus 是正文输入框的焦点 */
@Stable
internal class PanelMode(
    private val keyboardArea: KeyboardArea,
    private val focus: FocusRequester,
    private val focusManager: FocusManager,
    private val keyboard: SoftwareKeyboardController?,
    previewing: Boolean,
) {
    /** 正在看预览 */
    var previewing by mutableStateOf(previewing)
        private set

    /** 表情面板开着 */
    val stickers: Boolean get() = keyboardArea.stickers

    /** 表情面板开着时换回键盘，关着时收起键盘、表情面板占它的位置 */
    fun toggleStickers() {
        if (stickers) {
            type()
        } else {
            keyboardArea.stickers = true
            keyboard?.hide()
        }
    }

    /** show 为 true 时收起键盘和表情面板看预览，为 false 时回到正文接着打字 */
    fun preview(show: Boolean) {
        previewing = show
        if (show) {
            keyboardArea.stickers = false
            focusManager.clearFocus()
            keyboard?.hide()
        } else {
            type()
        }
    }

    /** 按返回键：先收起表情面板，再退出预览；都没开时返回 false，由外面关掉面板 */
    fun back(): Boolean {
        when {
            stickers -> keyboardArea.stickers = false
            previewing -> previewing = false
            else -> return false
        }
        return true
    }

    private fun type() {
        focus.requestFocus()
        keyboard?.show()
    }
}

@Composable
internal fun rememberPanelMode(keyboardArea: KeyboardArea, focus: FocusRequester): PanelMode {
    val focusManager = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    fun mode(previewing: Boolean) = PanelMode(keyboardArea, focus, focusManager, keyboard, previewing)
    return rememberSaveable(keyboardArea, focus, focusManager, keyboard, saver = Saver(save = { it.previewing }, restore = ::mode)) { mode(previewing = false) }
}
