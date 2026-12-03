package com.coderzoe.seekx.editor

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.DialogAction

/** 发出去之前的扣费确认：有扣费说明时先弹确认框，点"继续"才发 */
class FeeConfirm {
    /** 确认框里的扣费说明，没弹框时为 null */
    internal var fee by mutableStateOf<String?>(null)
        private set
    private var send: () -> Unit = {}

    /** fee 为 null 时直接 send，否则弹框问过再 send */
    fun check(fee: String?, send: () -> Unit) {
        if (fee == null) return send()
        this.send = send
        this.fee = fee
    }

    internal fun proceed() = send()

    internal fun close() {
        fee = null
        send = {}
    }
}

/** [FeeConfirm] 要问时弹出的确认框 */
@Composable
fun FeeAlert(confirm: FeeConfirm) {
    val fee = confirm.fee ?: return
    Alert(
        onDismiss = confirm::close,
        title = "确认",
        message = fee,
        actions = listOf(DialogAction("取消") {}, DialogAction("继续", onClick = confirm::proceed)),
    )
}
