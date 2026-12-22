package com.coderzoe.seekx.feature.post

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.core.ReceiveCode
import com.coderzoe.seekx.core.ReceiveStats
import com.coderzoe.seekx.data.Payments
import com.coderzoe.seekx.data.isUnanswered
import com.coderzoe.seekx.data.userMessage
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** 付款面板走到哪一步，和网页付款页一样：向站点确认收款人、等用户确认、付完了 */
internal sealed interface PaymentStep {
    data object Preparing : PaymentStep

    /** receiver 是站点确认的收款人名字，站点没给时为 null；sending 是点了"确认转账"、在等站点 */
    data class Confirming(val receiver: String?, val sending: Boolean = false) : PaymentStep

    /** 付完的结果，message 照付款页：成功时固定一句，失败时是站点的原话；说不准时让用户去核对 */
    data class Done(val outcome: PaymentOutcome, val message: String) : PaymentStep
}

/** 付成了，没付成，或者没等到站点的回话、付没付说不准 */
internal enum class PaymentOutcome(val title: String) {
    Paid("转账成功"),
    Failed("转账失败"),
    Unanswered("没收到站点的回复"),
}

/** 正在进行的一次付款 */
internal data class Payment(val code: ReceiveCode, val step: PaymentStep)

/** 帖子里的收款码：卡片第一次显示时查付款情况；点"付款"后先向站点确认收款人，用户确认后付款，付款面板关掉后重新查那张卡的付款情况 */
internal class PostPayments(private val payments: Payments, private val scope: CoroutineScope, private val actionScope: CoroutineScope) {
    private val stats = mutableStateMapOf<ReceiveCode, ReceiveStats>()
    private val loading = mutableSetOf<ReceiveCode>()

    /** 打开着的付款面板，没打开时为 null */
    var current by mutableStateOf<Payment?>(null)
        private set

    fun stats(code: ReceiveCode): ReceiveStats? = stats[code]

    /** 卡片显示时调用，查到过就不再查。哪一项查不到时那一项空着，和网页一样 */
    fun load(code: ReceiveCode) {
        if (code !in stats) refresh(code)
    }

    fun pay(code: ReceiveCode) {
        if (current != null) return
        val started = Payment(code, PaymentStep.Preparing)
        current = started
        scope.launch {
            val step = attempt { PaymentStep.Confirming(payments.prepare(code)) }
            if (current === started) current = started.copy(step = step)
        }
    }

    /** 用户在面板里点了"确认转账" */
    fun confirm() {
        val confirming = current ?: return
        val step = confirming.step as? PaymentStep.Confirming ?: return
        if (step.sending) return
        val started = confirming.copy(step = step.copy(sending = true))
        current = started
        actionScope.launch {
            val done = attempt {
                payments.pay(started.code)
                PaymentStep.Done(PaymentOutcome.Paid, PAID_MESSAGE)
            }
            if (current === started) current = started.copy(step = done)
        }
    }

    /** 面板关掉了：取消、看完结果，或者还在确认收款人时就关了 */
    fun close() {
        val code = current?.code ?: return
        current = null
        refresh(code)
    }

    private fun refresh(code: ReceiveCode) {
        if (!loading.add(code)) return
        scope.launch {
            try {
                stats[code] = payments.stats(code)
            } finally {
                loading.remove(code)
            }
        }
    }

    /** 做一步，站点拒绝或出错时换成失败的结果，说法用站点的原话；转没转说不准时让用户先去核对 */
    private suspend fun attempt(step: suspend () -> PaymentStep): PaymentStep = try {
        step()
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        if (e.isUnanswered) PaymentStep.Done(PaymentOutcome.Unanswered, CHECK_RECORDS) else PaymentStep.Done(PaymentOutcome.Failed, e.userMessage())
    }

    private companion object {
        /** 付款页成功时的原话 */
        const val PAID_MESSAGE = "转账已完成，点击关闭转账窗口"
        const val CHECK_RECORDS = "请先到星辰记录里核对"
    }
}
