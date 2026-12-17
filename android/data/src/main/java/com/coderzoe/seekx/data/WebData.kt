package com.coderzoe.seekx.data

import android.webkit.CookieManager
import android.webkit.WebStorage
import android.webkit.WebView
import androidx.webkit.ProfileStore
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.UUID

/** 账号那几套网页数据的名字开头 */
private const val NAME_PREFIX = "account-"

/** 登录专用的那套网页数据的名字：不属于任何账号，也不是没登录时用的那套 */
private const val SIGN_IN = "sign-in"

/**
 * 网页数据：每个账号一套（WebView 的 Profile），Cookie、网页存储、网页缓存都分开，没登录时用默认那套（名字为 null）；
 * 登录过程中的网页另用登录专用的一套（[signIn]），登录成了才把站点的 Cookie 交给账号那套。
 * 手机上的 WebView 不能分开多套时，所有账号和登录都用默认那套。[selected] 是现在用的那套，新建的站点网页和原生请求都用它。都要在主线程调用
 */
internal class WebData {
    /** 这台手机上的 WebView 能不能分开多套：要能建多套，还要能把一套里的 Cookie 连同有效期读出来交给另一套（登录成了交给账号） */
    val separate: Boolean = WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE) &&
        WebViewFeature.isFeatureSupported(WebViewFeature.GET_COOKIE_INFO)

    /** 登录过程中的网页（验证框、过 Cloudflare 验证的后台网页、站点的登录网页）用的那一套；不能分开多套时只有默认那套 */
    val signIn: String? = if (separate) SIGN_IN else null

    /** 现在用的那套，null 是默认那套 */
    @Volatile var selected: String? = null

    /** 新登录进来的账号用的那套网页数据的名字；不能分开多套时为 null（默认那套） */
    fun newAccountData(): String? = if (separate) NAME_PREFIX + UUID.randomUUID() else null

    /** 清空登录专用那一套里的 Cookie 和网页存的数据；不能分开多套时它就是默认那套、属于当前账号，不动 */
    suspend fun clearSignIn() {
        empty(signIn ?: return)
    }

    /** 清空这一套里的 Cookie 和网页存的数据 */
    suspend fun empty(name: String?) {
        WebViewCookieJar(cookies(name)).clear()
        withContext(Dispatchers.Main) { storage(name).deleteAllData() }
    }

    /** 这套网页数据的 Cookie 库 */
    fun cookies(name: String?): CookieManager = profile(name)?.cookieManager ?: CookieManager.getInstance()

    /** 这套网页数据里网页自己存的数据 */
    fun storage(name: String?): WebStorage = profile(name)?.webStorage ?: WebStorage.getInstance()

    /** 让刚建好的 view 用这套网页数据，要在它做任何别的事之前调用 */
    fun use(view: WebView, name: String?) {
        if (name != null) WebViewCompat.setProfile(view, name)
    }

    /** 现在还在的每一套，默认那套是 null */
    fun all(): List<String?> {
        if (!separate) return listOf(null)
        return listOf(null) + ProfileStore.getInstance().allProfileNames.filter { it.startsWith(NAME_PREFIX) || it == SIGN_IN }
    }

    /** 删掉 except 以外的每一套账号网页数据，这次运行里用过的不动 */
    fun removeAll(except: Set<String>) {
        if (!separate) return
        val store = ProfileStore.getInstance()
        store.allProfileNames.filter { it.startsWith(NAME_PREFIX) && it !in except }.forEach { name ->
            try {
                store.deleteProfile(name)
            } catch (e: IllegalStateException) {
                Diagnostics.failed("删掉不属于任何账号的网页数据", e)
            }
        }
    }

    private fun profile(name: String?) = name?.let { ProfileStore.getInstance().getOrCreateProfile(it) }
}
