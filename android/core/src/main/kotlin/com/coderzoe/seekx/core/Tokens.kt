package com.coderzoe.seekx.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** 站点令牌：设备令牌（登录时带上，站点靠它认出是同一台设备）和 CSRF 令牌（买邀请码时带上），还没有的为 null */
@Serializable
data class SiteTokens(val security: String? = null, val csrf: String? = null)

/** 写请求和站点令牌的关系，照网页 */
enum class TokenUse {
    None,

    /** 带上 CSRF 令牌：买邀请码 */
    Csrf,

    /** 回复头里有新令牌就换上：改密码 */
    Renew,

    /** 带上设备令牌，回复头里有新令牌就换上：登录（网页还带浏览器指纹 x-integrity-token，app 给不出，不带） */
    SignIn,
}

/** 站点网页存在本地的两种令牌，app 存在每个账号的记录里：登录、改密码的回复头里给新的，登录时带上设备令牌，买邀请码时带上 CSRF 令牌 */
internal object Tokens {
    private const val SECURITY_HEADER = "x-security-token"
    private const val CSRF_HEADER = "x-csrf-token"

    /** 网页把两种令牌原样存在本地存储的这两个名字下，每次用时才读（2026-12-18 读站点 tokens 模块核对） */
    private const val SECURITY_KEY = "security_token"
    private const val CSRF_KEY = "csrf_token"

    /** 读出网页本地存储里的两种令牌，结果是 {security, csrf}，没有的为 null */
    const val READ_SCRIPT = "({security: localStorage.getItem('$SECURITY_KEY'), csrf: localStorage.getItem('$CSRF_KEY')})"

    /** 网页开始加载时执行：是站点的网页时，本地存储里还没有的那种放进 tokens 里的，网页自己存过的不动；tokens 两种都没有时为 null */
    fun seedScript(tokens: SiteTokens): String? {
        val items = listOfNotNull(tokens.security?.let { SECURITY_KEY to it }, tokens.csrf?.let { CSRF_KEY to it })
        if (items.isEmpty()) return null
        val puts = items.joinToString("") { (key, value) ->
            "if (localStorage.getItem('$key') === null) localStorage.setItem('$key', ${JsonPrimitive(value)});"
        }
        return "if (location.origin === '${NodeSeek.BASE_URL}') { $puts }"
    }

    /** [READ_SCRIPT] 读出的结果，读不成时当作网页里没有令牌 */
    fun parse(json: String): SiteTokens {
        val read = runCatching { Json.parseToJsonElement(json) }.getOrNull() as? JsonObject ?: return SiteTokens()
        fun value(name: String) = (read[name] as? JsonPrimitive)?.takeIf { it.isString }?.content?.takeIf { it.isNotEmpty() }
        return SiteTokens(value("security"), value("csrf"))
    }

    /** 没有 CSRF 令牌时网页带的值 */
    private const val MISSING = "null"

    fun headers(use: TokenUse, tokens: SiteTokens): Map<String, String> = when (use) {
        TokenUse.Csrf -> mapOf(CSRF_HEADER to (tokens.csrf ?: MISSING))
        TokenUse.SignIn -> tokens.security?.let { mapOf(SECURITY_HEADER to it) }.orEmpty()
        TokenUse.None, TokenUse.Renew -> emptyMap()
    }

    /** 收到回复之后的令牌：回复头里给了新的就换上，没给的照旧；不用换令牌的请求，或者回复里一个也没给时为 null */
    fun renewed(use: TokenUse, tokens: SiteTokens, header: (String) -> String?): SiteTokens? {
        if (use != TokenUse.Renew && use != TokenUse.SignIn) return null
        val security = header(SECURITY_HEADER)?.takeIf { it.isNotEmpty() }
        val csrf = header(CSRF_HEADER)?.takeIf { it.isNotEmpty() }
        if (security == null && csrf == null) return null
        return SiteTokens(security ?: tokens.security, csrf ?: tokens.csrf)
    }
}
