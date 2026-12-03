package com.coderzoe.seekx.ui

import android.view.View
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalView
import androidx.core.view.HapticFeedbackConstantsCompat
import androidx.core.view.ViewCompat

/**
 * app 的触感反馈，各处按发生了什么调用，不自己挑震动的种类；只在手上的动作生效时震，跟着系统设置，系统关了触摸反馈就不震。
 * 新系统才有的震动，在旧系统上由兼容库换成最接近的老震动。
 * 用到的地方：长按弹菜单、开始选字、长按看大图弹保存，列表左滑拉过触发的位置，图床多选每选中或取消一张
 */
class Haptics internal constructor(private val view: View) {
    /** 长按生效：弹出菜单、开始选字、进入多选 */
    fun longPress() = play(HapticFeedbackConstantsCompat.LONG_PRESS)

    /** 拖过了松手就会触发的那个位置 */
    fun threshold() = play(HapticFeedbackConstantsCompat.GESTURE_THRESHOLD_ACTIVATE)

    /** 多选时选中或取消了一项 */
    fun selectionChanged() = play(HapticFeedbackConstantsCompat.SEGMENT_TICK)

    private fun play(feedback: Int) {
        ViewCompat.performHapticFeedback(view, feedback)
    }
}

@Composable
fun rememberHaptics(): Haptics {
    val view = LocalView.current
    return remember(view) { Haptics(view) }
}
