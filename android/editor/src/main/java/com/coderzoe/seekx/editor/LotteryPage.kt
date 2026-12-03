package com.coderzoe.seekx.editor

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.Composable
import com.coderzoe.seekx.core.NodeSeek

/** 插入抽奖的整页表单，点"生成链接"照网页检查，填好了把开奖链接插到光标处 */
@Composable
internal fun LotteryPage(text: TextFieldState, postId: Long, onClose: () -> Unit) {
    val form = rememberLotteryForm(postId)

    fun generate() {
        val draw = form.generate() ?: return
        text.insertSnippet(NodeSeek.lotterySnippet(draw))
        onClose()
    }

    InsertPage(title = "抽奖信息", onClose = onClose, action = "生成链接", onAction = ::generate) {
        LotteryFields(form)
    }
}
