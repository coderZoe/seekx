package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** 站点拒绝了这次操作，message 是站点的原话，站点没给时是网页这时的说法 */
open class SiteRefusal(message: String) : Exception(message)

/** 回复读不懂：不是该有的 JSON 或页面，或者缺了该有的内容，给用户看的说法由数据层定 */
class UnreadableReply : Exception()

/** 站点的响应：接口是否接受了这次请求，是不是 Cloudflare 的验证页，是不是被限速拒绝 */
internal object Responses {
    /** Cloudflare 拦下请求时的响应头、状态码和页面标题 */
    private const val CHALLENGE_MITIGATED = "challenge"
    private val CHALLENGE_CODES = setOf(403, 503)
    private const val CHALLENGE_TITLE = "<title>Just a moment...</title>"

    /** 请求太快时源站的 nginx 直接返回的状态码，站点程序没收到这个请求 */
    private const val RATE_LIMITED = 503

    /** 站点拦下请求时 Cloudflare 把它跳去的提醒页（2026-11-26 核对），页面标题是"提醒，禁止扫描"，f 带着被拦下的地址 */
    private const val SCAN_WARNING_PAGE = "https://warning.nodeseek.com/scan"
    private const val BLOCKED_PARAM = "?f="
    const val SCAN_WARNING = "禁止扫描"

    /** 读取接口的响应，站点拒绝时抛出 [SiteRefusal]，原因用站点的原话，站点没给时用 refused */
    fun accepted(text: String, refused: String = "操作失败"): JsonObject {
        val json = parseJsonObject(text) ?: throw UnreadableReply()
        if (json.bool("success") != true) throw SiteRefusal(json.message() ?: refused)
        return json
    }

    /** 站点不接受时回复里说的原因，回复不是这样的 JSON 时为 null */
    fun refusal(text: String): SiteRefusal? {
        val json = parseJsonObject(text) ?: return null
        if (json.bool("success") == true) return null
        return json.message()?.let(::SiteRefusal)
    }

    fun isChallenge(status: Int, body: String, cfMitigated: String?): Boolean =
        cfMitigated == CHALLENGE_MITIGATED || (status in CHALLENGE_CODES && body.contains(CHALLENGE_TITLE))

    /** 先排除了 Cloudflare 验证页之后，这个状态码表示请求太快、被站点拒绝 */
    fun isRateLimited(status: Int): Boolean = status == RATE_LIMITED

    /** url 是禁止扫描的提醒页时返回被拦下的地址，提醒页的 f 后面原样带着它（不编码，里面可能还有 ? 和 &），没带时为空；不是提醒页时为 null */
    fun scanBlocked(url: String?): String? {
        if (url == null || !url.startsWith(SCAN_WARNING_PAGE)) return null
        return url.substringAfter(BLOCKED_PARAM, "")
    }

    private fun JsonObject.message(): String? = (this["message"] as? JsonPrimitive)?.content
}
