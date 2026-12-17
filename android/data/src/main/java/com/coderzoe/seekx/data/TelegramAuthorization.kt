package com.coderzoe.seekx.data

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Message
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebView
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.SiteRefusal
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.merge
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

private const val BRIDGE = "SeekXTelegram"

/** 一次取 Telegram 授权的结果：拿到了授权数据，或者用户关掉了授权页 */
internal sealed interface TelegramAuth {
    class Granted(val data: String) : TelegramAuth

    data object Closed : TelegramAuth
}

/**
 * 照网页取 Telegram 授权：在隐藏的站点网页里加载 Telegram 登录组件，组件弹出的 Telegram 授权页交给界面显示（[page]），
 * 用户在里面登录、到 Telegram 里确认、同意以后拿到授权数据；授权页里打开 Telegram app 的链接交给系统。
 * 网页在借来的临时网页数据里，开始前放进账号的 Cookie，拿到授权时把网页里 Cookie 的变化合回账号
 */
internal class TelegramAuthorization(private val context: Context, private val webViews: WebViews, private val webData: WebData, private val pacer: RequestPacer) {
    private val shown = MutableStateFlow<WebView?>(null)
    private var closing: CompletableDeferred<TelegramAuth>? = null

    /** 要给用户看的 Telegram 授权页，没在取授权时为 null */
    val page: StateFlow<WebView?> = shown

    /**
     * 用 botId 以 cookies 这个账号的身份取一次授权，组件没拿到授权时抛出带网页原话的 [SiteRefusal]，网页连不上站点时抛出带原因的 SiteError；
     * 授权页 [TELEGRAM_PAGE_TIMEOUT_MS] 内没交给用户时抛出 [TELEGRAM_UNREACHABLE]，交出来以后等用户操作，不计时
     */
    suspend fun run(botId: String, cookies: SessionCookies): TelegramAuth = withContext(Dispatchers.Main) {
        webViews.ensureSiteReachable(PAGES_BLOCKED_TELEGRAM)
        val data = webData.page(PageUse.Telegram)
        val result = CompletableDeferred<TelegramAuth>()
        closing = result
        try {
            data.open(cookies.cookies)
            val host = hostPage(result, botId, data.name)
            try {
                pacer.acquire(SiteWork.current(), page = true)
                host.loadUrl(NodeSeek.SETTING_PAGE.url)
                withTimeoutOrNull(TELEGRAM_PAGE_TIMEOUT_MS) { merge<Any>(shown.filterNotNull(), flow { emit(result.await()) }).first() }
                    ?: throw SiteError(TELEGRAM_UNREACHABLE)
                result.await().also { if (it is TelegramAuth.Granted) data.takeBack(cookies) }
            } finally {
                shown.value?.destroy()
                shown.value = null
                host.destroy()
            }
        } finally {
            closing = null
            data.close()
        }
    }

    /** 用户关掉了授权页 */
    fun close() {
        closing?.complete(TelegramAuth.Closed)
    }

    /** 站点网页，在 pages 这套网页数据上，由调用的地方领了名额再打开：登录组件按网页的来源（www.nodeseek.com）认机器人，所以要在站点网页里跑 */
    private fun hostPage(result: CompletableDeferred<TelegramAuth>, botId: String, pages: String?) = webViews.site(pages).apply {
        settings.setSupportMultipleWindows(true)
        settings.javaScriptCanOpenWindowsAutomatically = true
        addJavascriptInterface(Bridge(result), BRIDGE)
        webChromeClient = Windows(pages)
        webViewClient = object : SiteWebViewClient(webViews) {
            private var started = false

            override fun onPageFinished(view: WebView, url: String) {
                if (started) return
                started = true
                view.evaluateJavascript(NodeSeek.telegramAuthScript(BRIDGE, botId), null)
            }

            override fun onLoadFailed(view: WebView, reason: String) {
                result.completeExceptionally(SiteError(reason))
            }

            override fun onGone(view: WebView) {
                result.completeExceptionally(SiteError(PAGE_GONE))
            }
        }
    }

    /** 组件用 window.open 打开的 Telegram 授权页放进新的网页交给界面，和站点网页用同一套网页数据，授权页关掉自己时收起 */
    private inner class Windows(private val pages: String?) : WebChromeClient() {
        override fun onCreateWindow(view: WebView, isDialog: Boolean, isUserGesture: Boolean, resultMsg: Message): Boolean {
            val popup = webViews.outside(pages).apply {
                webViewClient = TelegramPage()
                webChromeClient = object : WebChromeClient() {
                    override fun onCloseWindow(window: WebView) {
                        if (shown.value === window) shown.value = null
                        window.destroy()
                    }
                }
            }
            (resultMsg.obj as WebView.WebViewTransport).webView = popup
            resultMsg.sendToTarget()
            shown.value = popup
            return true
        }
    }

    /** 授权页里网址以外的链接（比如打开 Telegram app 的 tg:）交给系统打开 */
    private inner class TelegramPage : AppWebViewClient(webViews) {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            val uri = request.url
            if (uri.scheme == "http" || uri.scheme == "https") return false
            try {
                context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(uri.toString())).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            } catch (_: ActivityNotFoundException) {
                Diagnostics.failed("打开 Telegram 的链接", ActivityNotFoundException(uri.scheme))
            }
            return true
        }
    }

    /** 组件的回调：拿到授权数据，或者没拿到 */
    private class Bridge(private val result: CompletableDeferred<TelegramAuth>) {
        @JavascriptInterface
        fun done(data: String) {
            result.complete(TelegramAuth.Granted(data))
        }

        @JavascriptInterface
        fun failed() {
            result.completeExceptionally(SiteRefusal(NodeSeek.TELEGRAM_BIND_FAILED))
        }
    }
}
