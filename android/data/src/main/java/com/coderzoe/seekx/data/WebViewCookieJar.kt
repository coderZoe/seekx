package com.coderzoe.seekx.data

import android.webkit.CookieManager
import androidx.webkit.CookieManagerCompat
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl

/** 站点首页：站点的 Cookie 按它读写 */
private const val SITE_ROOT = "${NodeSeek.BASE_URL}/"
private val SITE_URL = SITE_ROOT.toHttpUrl()

/** 一个访问（[WebSession]）收发的 Cookie：OkHttp 用，app 退到后台时写进磁盘，退出登录时清空 */
internal interface SessionCookies : CookieJar {
    /** 马上写进磁盘 */
    fun flush()

    /** 清掉所有的 Cookie */
    suspend fun clear()
}

/** 一套网页数据的 Cookie 库给 OkHttp 用：和那套网页数据里的网页共用，收到的 Cookie 交给它 */
internal class WebViewCookieJar(private val manager: CookieManager) : SessionCookies {
    override fun loadForRequest(url: HttpUrl): List<Cookie> {
        val header = manager.getCookie(url.toString()) ?: return emptyList()
        return header.split(';').mapNotNull { Cookie.parse(url, it.trim()) }
    }

    override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
        cookies.forEach { manager.setCookie(url.toString(), it.toString()) }
    }

    override fun flush() = manager.flush()

    override suspend fun clear() = withContext(Dispatchers.Main) {
        val done = CompletableDeferred<Unit>()
        manager.removeAllCookies { done.complete(Unit) }
        done.await()
        manager.flush()
    }

    /** 发往站点首页时带的 Cookie，复制一份 */
    fun copy(): List<Cookie> = loadForRequest(SITE_URL)

    /** 站点的 Cookie，Set-Cookie 的写法、带有效期等属性（要 [androidx.webkit.WebViewFeature.GET_COOKIE_INFO]） */
    suspend fun siteCookies(): List<String> = withContext(Dispatchers.Main) { CookieManagerCompat.getCookieInfo(manager, SITE_ROOT) }

    /** 这套网页数据里的 Cookie 整个换成站点的 cookies（Set-Cookie 的写法），写进磁盘 */
    suspend fun replace(cookies: List<String>) {
        clear()
        withContext(Dispatchers.Main) {
            cookies.forEach { manager.setCookie(SITE_ROOT, it) }
            manager.flush()
        }
    }
}

/**
 * 只记在内存里的 Cookie：从 initial 开始，站点回复给的连同有效期一起记下，不写进任何一套网页数据。
 * passes 是过 Cloudflare 验证的后台网页所在的那套网页数据，发请求时另外带上它里面这里没有的
 */
internal class MemoryCookies(initial: List<Cookie>, private val passes: CookieManager?) : SessionCookies {
    private val kept = initial.toMutableList()

    /** 记着、还没过期的 Cookie，Set-Cookie 的写法 */
    val current: List<String>
        get() = synchronized(kept) { kept.filter { it.expiresAt > System.currentTimeMillis() }.map(Cookie::toString) }

    override fun loadForRequest(url: HttpUrl): List<Cookie> {
        val now = System.currentTimeMillis()
        val own = synchronized(kept) { kept.filter { it.expiresAt > now && it.matches(url) } }
        val names = own.mapTo(HashSet()) { it.name }
        val passed = passes?.getCookie(url.toString()).orEmpty().split(';').mapNotNull { Cookie.parse(url, it.trim()) }
        return own + passed.filter { it.name !in names }
    }

    override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) = synchronized(kept) {
        cookies.forEach { cookie ->
            kept.removeAll { it.name == cookie.name && it.domain == cookie.domain && it.path == cookie.path }
            kept += cookie
        }
    }

    override fun flush() = Unit

    override suspend fun clear() = synchronized(kept) { kept.clear() }
}
