package com.coderzoe.seekx.data

import android.webkit.CookieManager
import android.webkit.WebStorage
import android.webkit.WebView
import androidx.webkit.CookieManagerCompat
import androidx.webkit.ProfileStore
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.withContext
import okhttp3.Cookie
import okhttp3.HttpUrl.Companion.toHttpUrl

/** 站点首页：站点的 Cookie 按它放进网页数据、从网页数据里读出 */
private const val SITE_ROOT = "${NodeSeek.BASE_URL}/"
private val SITE_URL = SITE_ROOT.toHttpUrl()

/** 只放验证框的网页用的那一套 */
private const val TOKEN = "token"

/** 要放进或收回账号 Cookie 的网页的用途，每种一套临时网页数据，同一时间只给一件事用 */
internal enum class PageUse(val profile: String) {
    /** 站点自己的登录网页 */
    SignIn("sign-in"),

    /** 过 Cloudflare 验证的隐藏网页 */
    Challenge("challenge"),

    /** 绑定 Telegram 的隐藏网页和授权页 */
    Telegram("telegram"),
}

/**
 * app 里网页的网页数据，都是临时的，账号的登录不放在这里。WebView 能分出多套时（Profile）每种用途一套，不能时都用默认那套（名字为 null）、一件一件来。
 * WebView 的网页数据只能存在手机上，所以借给一件事之前清空、用完再清空。要在主线程调用
 */
internal class WebData {
    private val separate = WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE)
    private val readsCookieInfo = WebViewFeature.isFeatureSupported(WebViewFeature.GET_COOKIE_INFO)
    private val locks: Map<PageUse, Mutex> =
        if (separate) PageUse.entries.associateWith { Mutex() } else Mutex().let { shared -> PageUse.entries.associateWith { shared } }

    /** 只放验证框的网页用的那一套：它不放也不收账号的 Cookie，不用借 */
    val tokenPages: String? = if (separate) TOKEN else null

    /** use 这种用途的一套，用之前 [PageData.open]，用完 [PageData.close] */
    fun page(use: PageUse): PageData {
        val name = use.profile.takeIf { separate }
        return PageData(name, locks.getValue(use), cookies(name), storage(name), readsCookieInfo)
    }

    /** 让刚建好的 view 用这套网页数据，要在它做任何别的事之前调用 */
    fun use(view: WebView, name: String?) {
        if (name != null) WebViewCompat.setProfile(view, name)
    }

    /** 现在还在的每一套，默认那套是 null */
    fun all(): List<String?> {
        if (!separate) return listOf(null)
        val names = PageUse.entries.map(PageUse::profile) + TOKEN
        return listOf(null) + ProfileStore.getInstance().allProfileNames.filter { it in names }
    }

    /** 这套网页数据的 Cookie 库 */
    fun cookies(name: String?): CookieManager = profile(name)?.cookieManager ?: CookieManager.getInstance()

    private fun storage(name: String?): WebStorage = profile(name)?.webStorage ?: WebStorage.getInstance()

    private fun profile(name: String?) = name?.let { ProfileStore.getInstance().getOrCreateProfile(it) }
}

/**
 * 借给一件事用的一套临时网页数据，[name] 是它的名字（null 是默认那套）：[open] 等前一件用完、清空、放进 Cookie；用完 [close] 清空、让给下一件。
 * 读不出 Cookie 有效期的 WebView 上，收回来的 Cookie 没有有效期，一直带到站点换掉它
 */
internal class PageData(
    val name: String?,
    private val lock: Mutex,
    private val manager: CookieManager,
    private val storage: WebStorage,
    private val readsCookieInfo: Boolean,
) {
    private var opened = false
    private var carried: List<SiteCookie> = emptyList()

    /** 等前一件用完，清空，放进 cookies 里站点的 */
    suspend fun open(cookies: List<SiteCookie>) {
        lock.lock()
        opened = true
        clear()
        carried = cookies.filter(SiteCookie::isSite)
        withContext(Dispatchers.Main) { carried.forEach { manager.setCookie(SITE_ROOT, it.toCookie().toString()) } }
    }

    /** 现在里面站点的 Cookie */
    suspend fun siteCookies(): List<SiteCookie> = withContext(Dispatchers.Main) {
        val lines = if (readsCookieInfo) CookieManagerCompat.getCookieInfo(manager, SITE_ROOT) else manager.getCookie(SITE_ROOT).orEmpty().split(';')
        lines.mapNotNull { Cookie.parse(SITE_URL, it.trim()) }.map(::SiteCookie)
    }

    /** 把网页里站点 Cookie 的变化（比 [open] 时放进来的）合进 into */
    suspend fun takeBack(into: SessionCookies) {
        val after = siteCookies()
        val before = carried.filter { it.toCookie().matches(SITE_URL) }
        into.update { it.applying(before, after, System.currentTimeMillis()) }
    }

    /** 清空，让给下一件；没 open 成时什么都不做。用的那件事被取消了也要做完，不然后面的都等不到 */
    suspend fun close() = withContext(NonCancellable) {
        if (!opened) return@withContext
        opened = false
        clear()
        lock.unlock()
    }

    private suspend fun clear() = withContext(Dispatchers.Main) {
        val done = CompletableDeferred<Unit>()
        manager.removeAllCookies { done.complete(Unit) }
        done.await()
        manager.flush()
        storage.deleteAllData()
    }
}
