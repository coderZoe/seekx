package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.NodeSeek
import kotlinx.serialization.Serializable
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl

/** 存在本机的一列 Cookie，一个一个读 */
internal object SiteCookieList : LenientList<SiteCookie>(SiteCookie.serializer())

/** 一个 Cookie：hostOnly 时只给 domain 这一个主机，否则给这个域名和它的子域名；expiresAt（毫秒）为 null 时不过期，一直带到站点换掉它 */
@Serializable
internal data class SiteCookie(
    val name: String,
    val value: String,
    val domain: String,
    val hostOnly: Boolean,
    val path: String,
    val expiresAt: Long?,
    val secure: Boolean,
    val httpOnly: Boolean,
) {
    constructor(cookie: Cookie) : this(
        cookie.name, cookie.value, cookie.domain, cookie.hostOnly, cookie.path, cookie.expiresAt.takeIf { cookie.persistent }, cookie.secure, cookie.httpOnly,
    )

    /** 同一个 Cookie：名字、域名、路径都一样 */
    val key: Triple<String, String, String> get() = Triple(name, domain, path)

    /** 是站点的 Cookie */
    val isSite: Boolean get() = if (hostOnly) NodeSeek.HOST == domain else NodeSeek.HOST == domain || NodeSeek.HOST.endsWith(".$domain")

    fun expired(now: Long): Boolean = expiresAt != null && expiresAt <= now

    fun toCookie(): Cookie = Cookie.Builder().name(name).value(value).path(path).apply {
        if (hostOnly) hostOnlyDomain(domain) else domain(domain)
        expiresAt?.let(::expiresAt)
        if (secure) secure()
        if (httpOnly) httpOnly()
    }.build()
}

/** 发往 url 的请求要带的 Cookie */
internal fun List<SiteCookie>.sentTo(url: HttpUrl, now: Long): List<Cookie> =
    filterNot { it.expired(now) }.map(SiteCookie::toCookie).filter { it.matches(url) }

/** 收下 received：同一个 Cookie 换成新的，过期的去掉 */
internal fun List<SiteCookie>.receiving(received: List<SiteCookie>, now: Long): List<SiteCookie> {
    val keys = received.mapTo(HashSet(), SiteCookie::key)
    return (filterNot { it.key in keys } + received).filterNot { it.expired(now) }
}

/** 网页里的 Cookie 从 before 变成 after：新加的和值变了的收下，网页里删掉的这里也删掉；只有有效期不同的不算变了 */
internal fun List<SiteCookie>.applying(before: List<SiteCookie>, after: List<SiteCookie>, now: Long): List<SiteCookie> {
    val removed = before.mapTo(HashSet(), SiteCookie::key) - after.mapTo(HashSet(), SiteCookie::key)
    val values = before.associate { it.key to it.value }
    return filterNot { it.key in removed }.receiving(after.filter { values[it.key] != it.value }, now)
}

/** 一个访问收发 Cookie 的地方：账号的存在账号记录里（[AccountCookies]），一次登录这类事只在内存里（[MemoryCookies]）。OkHttp 发请求时从这里取、收到的交给这里 */
internal interface SessionCookies : CookieJar {
    val cookies: List<SiteCookie>

    fun update(change: (List<SiteCookie>) -> List<SiteCookie>)

    override fun loadForRequest(url: HttpUrl): List<Cookie> = cookies.sentTo(url, System.currentTimeMillis())

    override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
        if (cookies.isNotEmpty()) update { it.receiving(cookies.map(::SiteCookie), System.currentTimeMillis()) }
    }
}

/** 一个身份的 Cookie，存在账号记录里：owner 是账号的 uid，null 是没登录时的。只收站点的；这个账号已经不在手机上时不写 */
internal class AccountCookies(private val owner: Long?, private val sessionStore: SessionStore) : SessionCookies {
    override val cookies: List<SiteCookie> get() = sessionStore.cookies(owner)

    override fun update(change: (List<SiteCookie>) -> List<SiteCookie>) = sessionStore.updateCookies(owner) { change(it).filter(SiteCookie::isSite) }
}

/** 只在内存里的 Cookie */
internal class MemoryCookies(initial: List<SiteCookie> = emptyList()) : SessionCookies {
    @Volatile override var cookies: List<SiteCookie> = initial
        private set

    @Synchronized override fun update(change: (List<SiteCookie>) -> List<SiteCookie>) {
        cookies = change(cookies)
    }
}
