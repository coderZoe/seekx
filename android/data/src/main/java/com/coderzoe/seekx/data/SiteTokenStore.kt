package com.coderzoe.seekx.data

import android.content.Context
import com.coderzoe.seekx.core.SiteTokens

/** 本机存站点令牌的那一块，和键里的两种令牌 */
private const val FILE = "site-tokens"
private const val SECURITY = "security"
private const val CSRF = "csrf"

/** 默认那套网页数据（名字为 null）在键里的名字 */
private const val DEFAULT = "default"

/** 站点令牌，按网页数据分开存：站点网页把它们存在网页的本地存储里，app 自己发请求，就由 app 照样每套网页数据存一份 */
internal class SiteTokenStore(context: Context) {
    private val saved = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun read(webData: String?): SiteTokens = SiteTokens(saved.getString(key(webData, SECURITY), null), saved.getString(key(webData, CSRF), null))

    fun write(webData: String?, tokens: SiteTokens) {
        saved.edit().putString(key(webData, SECURITY), tokens.security).putString(key(webData, CSRF), tokens.csrf).apply()
    }

    /** 不再用的一套网页数据，它的令牌一起删掉 */
    fun discard(webData: String) {
        saved.edit().remove(key(webData, SECURITY)).remove(key(webData, CSRF)).apply()
    }

    private fun key(webData: String?, kind: String) = "${webData ?: DEFAULT}/$kind"
}
