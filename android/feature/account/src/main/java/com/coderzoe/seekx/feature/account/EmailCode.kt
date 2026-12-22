package com.coderzoe.seekx.feature.account

import android.os.SystemClock
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.FormField
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private const val SECOND_MS = 1000L

/**
 * 邮箱验证码：填码的框和发码，发码交给 sendTo（过人机验证再让站点发），和网页一样发之前查邮箱像不像邮箱、过 60 秒才能再发。
 * 发码是表单的中间一步，结果写在验证码框下面（[EmailCodeNote]）：没发出去的原因，或者倒数期间的已经发送
 */
@Stable
internal class EmailCode(
    private val scope: CoroutineScope,
    private val sendTo: suspend (address: String) -> Unit,
) {
    /** 填验证码的框 */
    val field = TextFieldState()

    /** 还要过几秒才能再发，0 时可以发 */
    var resendIn by mutableIntStateOf(0)
        private set

    /** 没发出去的原因，下次发码前一直留着 */
    var error by mutableStateOf<String?>(null)
        private set

    val sending = Work(scope, Throwable::userMessage) { error = it }

    /** 刚发出去、还在倒数时验证码框下面写的网页原话 */
    val sent: String? get() = NodeSeek.EMAIL_CODE_SENT.takeIf { resendIn > 0 }

    /** 照网页先查 address 像不像邮箱，再把验证码发过去 */
    fun send(address: String) {
        if (resendIn > 0) return
        error = NodeSeek.emailAddressProblem(address)
        if (error != null) return
        sending.start {
            sendTo(address)
            countDown()
        }
    }

    /** 换到别的步骤时清掉填的验证码和没发出去的原因，倒数照常 */
    fun clear() {
        field.clearText()
        error = null
    }

    /** 倒数到能再发的那一刻，每秒照时钟算还剩几秒：用户去邮箱看验证码时系统会停住 app，回来马上是对的 */
    private fun countDown() {
        val end = SystemClock.elapsedRealtime() + NodeSeek.EMAIL_CODE_INTERVAL_SECONDS * SECOND_MS
        scope.launch {
            do {
                val left = (end - SystemClock.elapsedRealtime()).coerceAtLeast(0)
                resendIn = ((left + SECOND_MS - 1) / SECOND_MS).toInt()
                delay(left % SECOND_MS + 1)
            } while (left > 0)
        }
    }
}

/** 填邮箱验证码的框，右边是发码的按钮，下面是发码的结果；note 是还没有结果时下面写的说明 */
@Composable
internal fun EmailCodeField(code: EmailCode, onSend: () -> Unit, modifier: Modifier = Modifier, note: String? = null) {
    Column(modifier) {
        FormField(
            code.field,
            placeholder = "验证码",
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            trailing = { EmailCodeSendButton(code, onSend) },
        )
        EmailCodeNote(code, note = note)
    }
}

/** 验证码框下面的一行：没发出去的原因，倒数期间的已经发送，都没有时写 note */
@Composable
internal fun EmailCodeNote(code: EmailCode, modifier: Modifier = Modifier, note: String? = null) {
    FormResult(code.error, code.sent, modifier.padding(top = 4.dp), note)
}

/** 发码的按钮："发送验证码"，发出后倒数"重新发送(Ns)" */
@Composable
internal fun EmailCodeSendButton(code: EmailCode, onSend: () -> Unit) {
    val resendIn = code.resendIn
    PlainTextButton(
        text = if (resendIn > 0) "重新发送(${resendIn}s)" else "发送验证码",
        onClick = onSend,
        enabled = resendIn == 0,
        busy = code.sending.running,
    )
}
