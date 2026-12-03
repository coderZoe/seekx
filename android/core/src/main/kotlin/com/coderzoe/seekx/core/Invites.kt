package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.put
import java.time.Instant

/** 我的一个邀请码：码、用没用过、创建时间 */
data class InviteCode(val code: String, val used: Boolean, val created: Instant?)

/** 买邀请码用鸡腿还是星辰 */
enum class InvitePayment(internal val api: String) {
    Coin("coin"),
    Stardust("stardust"),
}

/** 我的邀请码和购买，和网页的邀请页一致 */
internal object Invites {
    val PRICES_URL = siteApi("/api/invite/config")
    private const val BUY_PATH = "/api/invite/buyOne"

    /** 网页的邀请码列表每页 50 个 */
    private const val PER_PAGE = 50

    fun listUrl(page: Int) = siteApi("/api/invite/list?page=$page")

    /** 我的邀请码的第 page 页 */
    fun list(text: String, page: Int): Page<InviteCode, Int> {
        val json = Responses.accepted(text)
        val codes = json.items("data").mapNotNull { item ->
            InviteCode(item.str("code") ?: return@mapNotNull null, item.truthy("applied"), item.time("created_at"))
        }
        val total = json.int("total") ?: 0
        return numberedPage(codes, page, (total + PER_PAGE - 1) / PER_PAGE)
    }

    /** 每种付法要多少，站点没开放的付法不在里面 */
    fun prices(text: String): Map<InvitePayment, Int> {
        val payment = Responses.accepted(text)["payment"] as? JsonObject ?: return emptyMap()
        return InvitePayment.entries.mapNotNull { kind ->
            val option = payment[kind.api] as? JsonObject ?: return@mapNotNull null
            val cost = option.int("cost") ?: return@mapNotNull null
            if (option.truthy("enabled")) kind to cost else null
        }.toMap()
    }

    fun buyRequest(payment: InvitePayment) = SiteRequest(
        path = BUY_PATH,
        body = Requests.json { put("payment", payment.api) },
        headers = mapOf(Requests.CHALLENGE_HEADER to Requests.CHALLENGE_TOKEN),
        tokens = TokenUse.Csrf,
    )

    /** 买完剩下的鸡腿或星辰：回复里和付法同名的字段。站点拒绝时抛出 [SiteRefusal] */
    fun bought(text: String, payment: InvitePayment): Int? = Responses.accepted(text).int(payment.api)
}
