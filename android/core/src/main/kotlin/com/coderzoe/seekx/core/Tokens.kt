package com.coderzoe.seekx.core

import kotlinx.serialization.Serializable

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
