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

    /** 删掉 webData 这套网页数据的令牌 */
    fun discard(webData: String?) {
        saved.edit().remove(key(webData, SECURITY)).remove(key(webData, CSRF)).apply()
    }

    /** 删掉 except 以外每一套账号网页数据的令牌，默认那套的不动 */
    fun removeAll(except: Set<String>) {
        val names = saved.all.keys.mapTo(HashSet()) { it.substringBefore('/') } - except - DEFAULT
        if (names.isEmpty()) return
        val edit = saved.edit()
        names.forEach { edit.remove(key(it, SECURITY)).remove(key(it, CSRF)) }
        edit.apply()
    }

    /** webData 这套网页数据上的访问用的令牌：读的是本机存的，换了新令牌就存下 */
    fun session(webData: String?): SessionTokens = SessionTokens(read(webData)) { write(webData, it) }

    private fun key(webData: String?, kind: String) = "${webData ?: DEFAULT}/$kind"
}

/** 一个访问（[WebSession]）用的站点令牌：账号的访问换了新令牌就存进本机，一次原生登录的只留在这次登录的内存里，登录成了才交给账号 */
internal class SessionTokens(initial: SiteTokens, private val save: (SiteTokens) -> Unit) {
    @Volatile var current: SiteTokens = initial
        private set

    fun update(next: SiteTokens) {
        current = next
        save(next)
    }

    companion object {
        /** 只在内存里的一份，开始时什么令牌都没有 */
        fun inMemory() = SessionTokens(SiteTokens(null, null)) {}
    }
}
