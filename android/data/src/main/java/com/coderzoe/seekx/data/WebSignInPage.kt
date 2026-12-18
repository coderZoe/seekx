package com.coderzoe.seekx.data

import android.webkit.WebView
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import com.coderzoe.seekx.core.MyAccount
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.SiteTokens
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** 打开站点网页由用户自己操作的两种情况 */
enum class WebSignIn(internal val url: String) {
    /** 站点自己的登录页，app 里的几种登录都走不通时用，网页上有的登录方式都能用 */
    SignIn(NodeSeek.LOGIN_URL),
    Register(NodeSeek.REGISTER_URL),
}

/**
 * 站点的登录或注册网页，在借来的临时网页数据（data）里，[view] 放进界面由用户自己操作：data 清空后才打开，
 * 网页开始加载时本地存储里放进 seed 这两种令牌（WebView 不支持在网页开始时执行脚本时不放），像登录过这个账号的浏览器；
 * 页面加载完读到登录信息，就连同站点的 Cookie 和网页里的令牌交给 onLoggedIn 一次，网页意外退出时调 onGone，从界面移除之后调用 destroy，data 清空归还
 */
class WebSignInPage internal constructor(
    private val webViews: WebViews,
    private val scope: CoroutineScope,
    pacer: RequestPacer,
    way: WebSignIn,
    private val data: PageData,
    seed: SiteTokens,
    private val onLoggedIn: suspend (MyAccount, List<SiteCookie>, SiteTokens) -> Unit,
    private val onGone: () -> Unit,
) {
    private var reported = false

    val view: WebView = webViews.site(data.name).apply {
        webViewClient = Watcher()
        val script = NodeSeek.seedPageTokensScript(seed)
        if (script != null && WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            WebViewCompat.addDocumentStartJavaScript(this, script, setOf(NodeSeek.BASE_URL))
        }
    }

    private val loader = PageLoader(view, scope, pacer, SiteWork.Interactive)

    private val opening = scope.launch {
        data.open(emptyList())
        loader.load(way.url)
    }

    fun destroy() {
        opening.cancel()
        loader.cancel()
        view.destroy()
        scope.launch { data.close() }
    }

    private inner class Watcher : SiteWebViewClient(webViews) {
        /** 用户自己看着的网页，出错页照样显示给用户 */
        override fun onLoadFailed(view: WebView, reason: String) = Unit

        override fun onGone(view: WebView) = this@WebSignInPage.onGone()

        override fun onPageFinished(view: WebView, url: String) {
            if (reported) return
            view.evaluateJavascript(NodeSeek.ACCOUNT_SCRIPT) { result ->
                val account = NodeSeek.parseAccount(result)
                if (!reported && account != null) {
                    reported = true
                    view.evaluateJavascript(NodeSeek.PAGE_TOKENS_SCRIPT) { tokens ->
                        scope.launch { onLoggedIn(account, data.siteCookies(), NodeSeek.parsePageTokens(tokens)) }
                    }
                }
            }
        }
    }
}
