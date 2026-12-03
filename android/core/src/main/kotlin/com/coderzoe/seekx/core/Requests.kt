package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonObjectBuilder
import kotlinx.serialization.json.buildJsonObject
import java.security.MessageDigest

/**
 * 一次写操作，由 app 直接 POST 给站点：body 是 JSON 内容，form 是表单上传（换头像），headers 是站点网页给这个接口另加的请求头，
 * signed 是要带请求签名，tokens 是它和站点令牌的关系
 */
data class SiteRequest(
    val path: String,
    val body: String?,
    val headers: Map<String, String> = emptyMap(),
    val signed: Boolean = false,
    val form: SiteForm? = null,
    val tokens: TokenUse = TokenUse.None,
) {
    init {
        require(form == null || body == null) { "表单上传没有 JSON 内容" }
    }
}

/** 表单上传的内容：按顺序的几个普通字段，最后一个文件 */
class SiteForm(val fields: List<Pair<String, String>>, val file: SiteFile)

/** 表单里的文件：字段名、文件名、类型和内容 */
class SiteFile(val field: String, val name: String, val type: String, val bytes: ByteArray)

/** 各种写操作共用的：网页发请求时带的请求头、请求签名、固定的请求头、请求内容的写法 */
internal object Requests {
    /** JSON 内容的类型，和站点网页写的一样不带字符集 */
    const val JSON_TYPE = "application/json"

    /**
     * 站点网页用 fetch 发写请求时浏览器自己带上的请求头，app 照带：从站点首页发出的同源请求。
     * 站点只接受 Origin 正是自己地址的写请求，其余一律回 high risk action
     */
    val PAGE_HEADERS: Map<String, String> = mapOf(
        "Accept" to "*/*",
        "Origin" to NodeSeek.BASE_URL,
        "Referer" to "${NodeSeek.BASE_URL}/",
        "Sec-Fetch-Site" to "same-origin",
        "Sec-Fetch-Mode" to "cors",
        "Sec-Fetch-Dest" to "empty",
    )

    /** 站点接口的请求签名放在这个请求头里，投票和转账要带 */
    const val SIGN_HEADER = "x-dynamic-sign"

    /** 退出登录和买邀请码时网页带的固定请求头 */
    const val CHALLENGE_HEADER = "x-csrf-challenge"
    const val CHALLENGE_TOKEN = "simple-token"

    /** 表态、收藏这些接口里 action 的两种值 */
    const val ADD = "add"
    const val REMOVE = "remove"

    /** 网页的请求签名：请求方法、完整地址、浏览器标识、请求内容用两个换行连起来，取 SHA-1 的十六进制 */
    fun sign(method: String, url: String, userAgent: String, body: String): String {
        val digest = MessageDigest.getInstance("SHA-1").digest(listOf(method, url, userAgent, body).joinToString("\n\n").toByteArray())
        return digest.joinToString("") { "%02x".format(it) }
    }

    fun json(fields: JsonObjectBuilder.() -> Unit) = buildJsonObject(fields).toString()
}
