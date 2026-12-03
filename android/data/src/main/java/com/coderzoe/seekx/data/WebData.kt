package com.coderzoe.seekx.data

import android.content.Context
import android.webkit.CookieManager
import android.webkit.WebStorage
import android.webkit.WebView
import androidx.webkit.ProfileStore
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import java.util.UUID

/** 本机记着要删的网页数据的那一块，和里面的键 */
private const val FILE = "web-data"
private const val DISCARDED_KEY = "discarded"

/** 账号那几套网页数据的名字开头 */
private const val NAME_PREFIX = "account-"

/**
 * 网页数据：每个账号一套（WebView 的 Profile），Cookie、网页存储、网页缓存都分开，没登录时用默认那套（名字为 null）。
 * 手机上的 WebView 不能分开多套时，所有账号都用默认那套。[selected] 是现在用的那套，新建的站点网页和原生请求都用它。都要在主线程调用
 */
internal class WebData(context: Context, private val tokens: SiteTokenStore) {
    private val saved = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    /** 这台手机上的 WebView 能不能分开多套 */
    val separate: Boolean = WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE)

    /** 现在用的那套，null 是默认那套 */
    @Volatile var selected: String? = null

    init {
        deleteDiscarded()
    }

    /** 给一次登录开一套新的网页数据；不能分开多套时为 null，用默认那套 */
    fun create(): String? = if (separate) NAME_PREFIX + UUID.randomUUID() else null

    /** 这套网页数据的 Cookie 库 */
    fun cookies(name: String?): CookieManager = profile(name)?.cookieManager ?: CookieManager.getInstance()

    /** 这套网页数据里网页自己存的数据 */
    fun storage(name: String?): WebStorage = profile(name)?.webStorage ?: WebStorage.getInstance()

    /** 让刚建好的 view 用这套网页数据，要在它做任何别的事之前调用 */
    fun use(view: WebView, name: String?) {
        if (name != null) WebViewCompat.setProfile(view, name)
    }

    /** 不再用的一套：它的站点令牌马上删掉；网页数据这次运行里已经用过的删不掉，记下来下次打开 app 时删 */
    fun discard(name: String) {
        tokens.discard(name)
        val names = saved.getStringSet(DISCARDED_KEY, emptySet()).orEmpty()
        saved.edit().putStringSet(DISCARDED_KEY, names + name).apply()
    }

    /** 现在还在的每一套，默认那套是 null */
    fun all(): List<String?> {
        if (!separate) return listOf(null)
        return listOf(null) + ProfileStore.getInstance().allProfileNames.filter { it.startsWith(NAME_PREFIX) }
    }

    private fun profile(name: String?) = name?.let { ProfileStore.getInstance().getOrCreateProfile(it) }

    /** 删掉上次记下不用的那几套，删不掉的留到下次 */
    private fun deleteDiscarded() {
        val names = saved.getStringSet(DISCARDED_KEY, emptySet()).orEmpty()
        if (names.isEmpty()) return
        val store = if (separate) ProfileStore.getInstance() else null
        val left = names.filter { name ->
            try {
                store?.deleteProfile(name)
                false
            } catch (e: IllegalStateException) {
                Diagnostics.failed("删掉不用的网页数据", e)
                true
            }
        }
        saved.edit().putStringSet(DISCARDED_KEY, left.toSet()).apply()
    }
}
