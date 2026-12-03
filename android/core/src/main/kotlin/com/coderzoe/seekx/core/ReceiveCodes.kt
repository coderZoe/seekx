package com.coderzoe.seekx.core

import java.net.URLDecoder
import java.net.URLEncoder
import kotlin.random.Random

/** 正文里的一个收款码：收款人、编号（Ref ID）、备注、每次付多少星辰、是不是一次性的 */
data class ReceiveCode(val memberId: Long, val refId: Long, val description: String, val amount: Long, val onetime: Boolean)

/** 一个收款码收到的付款：count 是付款记录的条数，stardust 是收到的星辰加起来 */
data class ReceivedPayments(val count: Int, val stardust: Long)

/** 收款码卡片下面写的付款情况：收到的付款，和我付过没有；照网页分开查，哪一项没查到时为 null */
data class ReceiveStats(val received: ReceivedPayments?, val paid: Boolean?)

/** 收款码的规则，和网页的收款码脚本一致：正文里的写法、生成时的默认值、付款情况怎么查 */
internal object ReceiveCodes {
    private const val TYPE = "stardust-receive"
    private const val LIST_PATH = "/api/stardust/list"

    /** 网页认的 nsapp 链接：类型只有小写字母、数字和横线，后面是不带空白的参数 */
    private val LINK = Regex("^nsapp://([-a-z0-9]+)(\\?\\S+)$")
    private val DIGITS = Regex("^\\d+$")

    /** 网页生成收款码时 Ref ID 的默认值：100 加上一个小于一亿的随机数 */
    private const val REF_ID_BASE = 100L
    private const val REF_ID_SPAN = 100_000_000

    /** 网页生成收款码时备注的默认值 */
    const val DEFAULT_DESCRIPTION = "Pay with Stardust"

    /** 正文里收款码链接（`data-href`）的内容，不是收款码时为 null，照网页：收款人、编号、数额都要是数字，备注取出后再解码一次，没有备注时是 "null" */
    fun parse(href: String): ReceiveCode? {
        val match = LINK.matchEntire(href) ?: return null
        if (match.groupValues[1] != TYPE) return null
        val params = queryParams(match.groupValues[2].removePrefix("?")) ?: return null
        fun number(key: String) = params[key]?.let(::number)
        return ReceiveCode(
            memberId = number("member_id") ?: return null,
            refId = number("ref_id") ?: return null,
            description = params["description"]?.let { decodeComponent(it) ?: return null } ?: "null",
            amount = number("diff") ?: return null,
            onetime = params["onetime"] == "true",
        )
    }

    /** 生成页填的数额和 Ref ID 能生成的收款码：都要是正文里认得出的数字，不是时为 null */
    fun snippet(memberId: Long, refId: String, description: String, amount: String, onetime: Boolean): String? {
        val ref = number(refId) ?: return null
        val diff = number(amount) ?: return null
        return snippet(memberId, ref, description, diff, onetime)
    }

    /** 收款码插入正文的写法，两边带空格，参数的顺序和编码和网页一样 */
    private fun snippet(memberId: Long, refId: Long, description: String, amount: Long, onetime: Boolean): String {
        val params = listOf("member_id" to "$memberId", "ref_id" to "$refId", "description" to description, "diff" to "$amount", "onetime" to "$onetime")
        return " nsapp://$TYPE?" + params.joinToString("&") { (key, value) -> "$key=${encodeComponent(value)}" } + " "
    }

    /** 生成收款码时 Ref ID 的默认值 */
    fun newRefId(): Long = REF_ID_BASE + Random.nextInt(REF_ID_SPAN)

    /** 这个收款码的所有付款记录 */
    fun paymentsUrl(code: ReceiveCode) = siteApi("$LIST_PATH?member_id=${code.memberId}&ref_id=${code.refId}", signed = true)

    /** 这个收款码里 me 付的记录，有记录就是付过 */
    fun myPaymentsUrl(code: ReceiveCode, me: Long) = siteApi("$LIST_PATH?member_id=${code.memberId}&ref_id=${code.refId}&peer_id=$me", signed = true)

    /** 付款记录的条数和收到的星辰，只加正数，和网页一样 */
    fun received(text: String): ReceivedPayments {
        val records = Responses.accepted(text).items("records")
        return ReceivedPayments(records.size, records.mapNotNull { it.long("diff") }.filter { it > 0 }.sum())
    }

    /** 我在这个收款码里有没有付款记录 */
    fun paid(text: String): Boolean = Responses.accepted(text).items("records").isNotEmpty()

    /** 收款码里的数字：只有数字、放得进 Long */
    private fun number(text: String) = text.takeIf(DIGITS::matches)?.toLongOrNull()

    /** 网页的 URLSearchParams：按 & 和 = 拆开，+ 当空格，同名的取第一个 */
    private fun queryParams(query: String): Map<String, String>? = try {
        query.split("&").filter { it.isNotEmpty() }.reversed().associate { pair ->
            val key = pair.substringBefore("=")
            val value = if ('=' in pair) pair.substringAfter("=") else ""
            URLDecoder.decode(key, Charsets.UTF_8.name()) to URLDecoder.decode(value, Charsets.UTF_8.name())
        }
    } catch (e: IllegalArgumentException) {
        null
    }

    /** 网页的 decodeURIComponent：只解 %XX，+ 照原样；写错时为 null，网页这时也不显示这张卡片 */
    private fun decodeComponent(text: String): String? = try {
        URLDecoder.decode(text.replace("+", "%2B"), Charsets.UTF_8.name())
    } catch (e: IllegalArgumentException) {
        null
    }

    /** 网页的 encodeURIComponent：字母数字和 -_.!~*'() 不编码，空格编成 %20 */
    private fun encodeComponent(text: String): String = URLEncoder.encode(text, Charsets.UTF_8.name())
        .replace("+", "%20")
        .replace("%21", "!")
        .replace("%27", "'")
        .replace("%28", "(")
        .replace("%29", ")")
        .replace("%7E", "~")
}
