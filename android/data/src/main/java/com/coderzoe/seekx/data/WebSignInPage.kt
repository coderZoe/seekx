package com.coderzoe.seekx.data

import android.webkit.WebView
import com.coderzoe.seekx.core.MyAccount
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.CoroutineScope

/** 打开站点网页由用户自己操作的两种情况 */
enum class WebSignIn(internal val url: String) {
    /** 站点自己的登录页，app 里的几种登录都走不通时用，网页上有的登录方式都能用 */
    SignIn(NodeSeek.LOGIN_URL),
    Register(NodeSeek.REGISTER_URL),
}

/** 站点的登录或注册网页，在 webData 这套网页数据里，[view] 放进界面由用户自己操作：页面加载完读到登录信息就交给 onLoggedIn 一次，网页意外退出时调 onGone，从界面移除之后调用 destroy，没登录成就销毁时调 onUnused */
class WebSignInPage internal constructor(
    private val webViews: WebViews,
    scope: CoroutineScope,
    pacer: RequestPacer,
    way: WebSignIn,
    webData: String?,
    private val onUnused: () -> Unit,
    private val onLoggedIn: (MyAccount) -> Unit,
    private val onGone: () -> Unit,
) {
    private var reported = false

    val view: WebView = webViews.site(webData).apply { webViewClient = Watcher() }

    private val loader = PageLoader(view, scope, pacer, SiteWork.Interactive).apply { load(way.url) }

    fun destroy() {
        loader.cancel()
        view.destroy()
        if (!reported) onUnused()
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
                    onLoggedIn(account)
                }
            }
        }
    }
}
