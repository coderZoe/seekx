package com.coderzoe.seekx.data

import android.graphics.Color
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebView
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.flow.StateFlow

private const val BRIDGE = "SeekXCheck"

/** 验证框的脚本没加载出来时给用户看的说明 */
private const val CHECK_UNAVAILABLE = "人机验证没加载出来，请检查网络"

/**
 * 发验证令牌的验证页：app 自己的页面里只放站点的验证框，页面地址算作站点首页（站点的 sitekey 只认 nodeseek.com），并不打开站点，
 * 验证框从 Cloudflare 加载。令牌用一次就作废，取走后验证框重新验证，换一个新的。网页建在 webData 这套网页数据上，它不放也不收账号的 Cookie
 */
internal class TokenPage(private val webViews: WebViews, webData: String?) : VerificationPage {
    private val token = VerificationToken()
    override val status: StateFlow<VerificationStatus> = token.status

    override val view: WebView = webViews.site(webData).apply {
        setBackgroundColor(Color.TRANSPARENT)
        addJavascriptInterface(Bridge(), BRIDGE)
        webViewClient = Watcher()
        loadDataWithBaseURL("${NodeSeek.BASE_URL}/", PAGE, "text/html", "utf-8", null)
    }

    /** 取走令牌，验证框随即重新验证；还没通过时抛出 SiteError。要在主线程调用 */
    fun take(): String {
        val taken = token.take() ?: throw SiteError(NOT_VERIFIED)
        view.evaluateJavascript(RESET, null)
        return taken
    }

    fun destroy() = view.destroy()

    private inner class Watcher : SiteWebViewClient(webViews) {
        /** 页面只放验证框：框上"隐私""帮助"这些链接不把整页跳走 */
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean = request.isForMainFrame

        override fun onLoadFailed(view: WebView, reason: String) = token.fail(reason)

        override fun onGone(view: WebView) = token.fail(PAGE_GONE)
    }

    /** 页面脚本在别的线程调用这里，转回主线程 */
    private inner class Bridge {
        /** 框画出来了，token 是框里的令牌，还没有或者过期了为空 */
        @JavascriptInterface
        fun shown(token: String) {
            onMainThread { this@TokenPage.token.report(token) }
        }

        /** 验证框的脚本没加载出来 */
        @JavascriptInterface
        fun unavailable() {
            onMainThread { token.fail(CHECK_UNAVAILABLE) }
        }
    }
}

/** 让验证框重新验证，框里的令牌先清空 */
private const val RESET = "turnstile.reset(); $BRIDGE.shown('');"

/** 只放验证框的页面：照站点只传 sitekey，令牌变了报告给 app；验证出错时框里自己显示原因、自己重试 */
private val PAGE = """
    <!doctype html>
    <html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
    <style>html, body { margin: 0; background: transparent; } #check { display: flex; justify-content: center; }</style>
    <script>
        function render() {
            turnstile.render('#check', {
                sitekey: '${NodeSeek.HUMAN_CHECK_SITE_KEY}',
                callback: function (token) { $BRIDGE.shown(token); },
                'expired-callback': function () { $BRIDGE.shown(''); },
                'timeout-callback': function () { $BRIDGE.shown(''); },
                'error-callback': function () { $BRIDGE.shown(''); },
            });
            $BRIDGE.shown('');
        }
    </script>
    <script src="${NodeSeek.HUMAN_CHECK_SCRIPT}" async defer onload="render()" onerror="$BRIDGE.unavailable()"></script>
    </head><body><div id="check"></div></body></html>
""".trimIndent()
