package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.ReceiveCode
import com.coderzoe.seekx.core.ReceiveStats
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext

/** 收款码：查付款情况、按收款码付款、生成收款码，和网页一致，都要登录 */
class Payments internal constructor(private val site: SiteClient, private val sessionStore: SessionStore, private val wallet: Wallet) {
    /** 收到的付款和我付过没有：照网页同时分开查，哪一项查不到时那一项为 null、记进日志；没登录时不查我付没付 */
    suspend fun stats(code: ReceiveCode): ReceiveStats = withContext(SiteWork.interactive(STATS_WORK)) {
        val me = sessionStore.user?.uid
        coroutineScope {
            val received = async { attempt("查收款码收到的付款") { site.read(NodeSeek.receivePaymentsUrl(code), parse = NodeSeek::parseReceivedPayments) } }
            val paid = me?.let { async { attempt("查我付没付") { site.read(NodeSeek.myReceivePaymentsUrl(code, it), parse = NodeSeek::parseReceivePaid) } } }
            ReceiveStats(received.await(), paid?.await())
        }
    }

    private suspend fun <T> attempt(what: String, read: suspend () -> T): T? = try {
        read()
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        Diagnostics.failed(what, e)
        null
    }

    /** 付款前向站点确认收款人，返回站点给的名字（没给时为 null），付款面板里用它 */
    suspend fun prepare(code: ReceiveCode): String? {
        sessionStore.requireUser("登录后才能付款")
        return NodeSeek.parsePaymentReceiver(site.post(NodeSeek.paymentPrepareRequest(code)))
    }

    /** 按收款码付款，转出后不可退回。付出后余额里的星辰跟着减少 */
    suspend fun pay(code: ReceiveCode) {
        sessionStore.requireUser("登录后才能付款")
        val owner = sessionStore.identity
        transferring { NodeSeek.checkPaid(site.post(NodeSeek.payRequest(code))) }
        wallet.adjust(owner) { it.copy(stardust = it.stardust - code.amount.toInt()) }
    }

    /** 插进正文的收款码，收款人是我；refId、amount 是生成页填的字，不能生成（不是数字、没登录）时为 null */
    fun snippet(refId: String, description: String, amount: String, onetime: Boolean): String? {
        val me = sessionStore.user?.uid ?: return null
        return NodeSeek.receiveSnippet(me, refId, description, amount, onetime)
    }

    private companion object {
        const val STATS_WORK = "收款码的付款情况"
    }
}
