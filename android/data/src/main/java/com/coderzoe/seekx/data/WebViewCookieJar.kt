package com.coderzoe.seekx.data

import android.webkit.CookieManager
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl

/** 一套网页数据的 Cookie 库给 OkHttp 用：和那套网页数据里的网页共用，收到的 Cookie 交给它 */
internal class WebViewCookieJar(private val manager: CookieManager) : CookieJar {
    override fun loadForRequest(url: HttpUrl): List<Cookie> {
        val header = manager.getCookie(url.toString()) ?: return emptyList()
        return header.split(';').mapNotNull { Cookie.parse(url, it.trim()) }
    }

    override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
        cookies.forEach { manager.setCookie(url.toString(), it.toString()) }
    }

    /** 马上写进磁盘 */
    fun flush() = manager.flush()

    /** 清掉这套网页数据里所有的 Cookie */
    suspend fun clear() = withContext(Dispatchers.Main) {
        val done = CompletableDeferred<Unit>()
        manager.removeAllCookies { done.complete(Unit) }
        done.await()
        manager.flush()
    }
}
