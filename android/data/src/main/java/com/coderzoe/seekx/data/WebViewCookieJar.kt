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

/** 站点首页：站点的 Cookie 按它读写 */
private const val SITE_ROOT = "${NodeSeek.BASE_URL}/"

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
 * 一次原生登录收发的 Cookie：站点给的只记在这次登录的内存里，连同有效期，登录成了照原样交给账号（[received]）。
 * 发请求时另外带上 pages（登录专用那套网页数据）里的，那是过 Cloudflare 验证的后台网页拿到的通行凭证，不属于账号，不交出去
 */
internal class SignInCookies(private val pages: CookieManager) : SessionCookies {
    private val kept = mutableListOf<Cookie>()

    /** 这次登录收到、还没过期的站点 Cookie，Set-Cookie 的写法 */
    val received: List<String>
        get() = synchronized(kept) { kept.filter { it.expiresAt > System.currentTimeMillis() }.map(Cookie::toString) }

    override fun loadForRequest(url: HttpUrl): List<Cookie> {
        val now = System.currentTimeMillis()
        val own = synchronized(kept) { kept.filter { it.expiresAt > now && it.matches(url) } }
        val names = own.mapTo(HashSet()) { it.name }
        val passes = pages.getCookie(url.toString()).orEmpty().split(';').mapNotNull { Cookie.parse(url, it.trim()) }
        return own + passes.filter { it.name !in names }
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
