package com.coderzoe.seekx.data

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.os.Handler
import android.os.Looper
import android.view.ContextThemeWrapper
import android.webkit.HttpAuthHandler
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.WebSettingsCompat
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.IOException
import java.net.InetSocketAddress
import java.net.Socket

/** WebView 在应用缓存目录下放它自己的缓存的那个目录 */
private const val WEBVIEW_CACHE_DIR = "WebView"

/** 在网页自己的脚本之前运行，不让网页注册 Service Worker */
private const val NO_SERVICE_WORKER = """
(() => {
    const container = navigator.serviceWorker;
    if (container) container.register = () => Promise.reject(new DOMException("Service workers are not used here", "NotSupportedError"));
})();
"""

private const val HTTPS_PORT = 443

/**
 * 建 app 里的 WebView，深浅色照建的那一刻 app 的外观设置：网页自己的深色样式按它，站点以外只有浅色样式的网页由 WebView 压暗；都用 webData 这套网页数据，默认是当前账号那一套。
 * 网页走 App 代理（见 [AppProxy]，WebView 要支持设代理），不走免代理直连：直连时照系统网络连
 */
internal class WebViews(private val context: Context, private val appSettings: Settings, private val data: WebData, private val connections: Connections) {
    /** 现在用的那套网页数据（当前账号的，没登录时是默认那套） */
    val current: String? get() = data.selected

    /** 访问站点用的：开脚本和本地存储，Cookie 和这套网页数据上的原生请求共用一份，不用站点的 Service Worker */
    @SuppressLint("SetJavaScriptEnabled")
    fun site(webData: String? = data.selected): WebView = WebView(themed()).apply {
        data.use(this, webData)
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        data.cookies(webData).setAcceptThirdPartyCookies(this, true)
        if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            WebViewCompat.addDocumentStartJavaScript(this, NO_SERVICE_WORKER, setOf("*"))
        }
    }

    /** 站点以外的网页，比如 Telegram 的授权页：开脚本和本地存储，只有浅色样式时深色下由 WebView 压暗 */
    @SuppressLint("SetJavaScriptEnabled")
    fun outside(webData: String? = data.selected): WebView = WebView(themed()).apply {
        data.use(this, webData)
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        if (WebViewFeature.isFeatureSupported(WebViewFeature.ALGORITHMIC_DARKENING)) WebSettingsCompat.setAlgorithmicDarkeningAllowed(settings, true)
    }

    /**
     * 站点网页连不连得上站点：网页和原生请求不走同一条路时（直连；走 App 代理而 WebView 不支持设代理），照网页会走的路试连（系统 DNS 给的地址、443 端口）。
     * 国内系统 DNS 给的是被污染的地址，常常不回应，不先试的话网页会干等到超时；走同一条路时原生请求连得上网页就连得上，不用试
     */
    suspend fun reachesSite(): Boolean {
        if (connections.pagesFollowRoute) return true
        return withContext(Dispatchers.IO) {
            try {
                Socket().use { it.connect(InetSocketAddress(NodeSeek.HOST, HTTPS_PORT), SITE_PAGE_REACH_TIMEOUT_MS) }
                true
            } catch (_: IOException) {
                false
            }
        }
    }

    /** 要在后台打开站点网页之前调用：连不上站点时抛出带 blocked 的 SiteError，见 [reachesSite] */
    suspend fun ensureSiteReachable(blocked: String) {
        if (!reachesSite()) throw SiteError(blocked)
    }

    /** 网页连本机转发时被要口令，替它回答；不是转发在要时返回 false */
    fun answerProxy(handler: HttpAuthHandler, realm: String): Boolean = connections.proxy.answer(handler, realm)

    /** 网页自己的缓存（站点的脚本、样式等）在磁盘上占多少字节 */
    fun cachedBytes(): Long = context.cacheDir.resolve(WEBVIEW_CACHE_DIR).walk().filter { it.isFile }.sumOf { it.length() }

    /** 清掉每一套网页数据里网页自己的缓存，Cookie 和网页存的数据不动，登录还在；要在主线程调用 */
    fun clearCache() {
        data.all().forEach { webData ->
            WebView(context).run {
                data.use(this, webData)
                clearCache(true)
                destroy()
            }
        }
    }

    /** 按 app 的外观设置定深浅色的环境，跟随系统时用系统的深浅色；应用自己的环境只跟着手机，不跟 app 的设置 */
    private fun themed(): Context {
        val system = context.resources.configuration
        val night = when (appSettings.appearance.value) {
            Appearance.Light -> Configuration.UI_MODE_NIGHT_NO
            Appearance.Dark -> Configuration.UI_MODE_NIGHT_YES
            Appearance.System -> system.uiMode and Configuration.UI_MODE_NIGHT_MASK
        }
        val config = Configuration(system).apply { uiMode = (uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or night }
        val theme = if (night == Configuration.UI_MODE_NIGHT_YES) android.R.style.Theme_Material_NoActionBar else android.R.style.Theme_Material_Light_NoActionBar
        return ContextThemeWrapper(context.createConfigurationContext(config), theme)
    }
}

/** app 里网页的 WebViewClient 都从它派生：走 App 代理时，网页连本机转发要的口令由它回答 */
internal abstract class AppWebViewClient(private val pages: WebViews) : WebViewClient() {
    final override fun onReceivedHttpAuthRequest(view: WebView, handler: HttpAuthHandler, host: String, realm: String) {
        if (!pages.answerProxy(handler, realm)) super.onReceivedHttpAuthRequest(view, handler, host, realm)
    }
}

/**
 * 站点网页的 WebViewClient 都从它派生：页面没加载出来时调 [onLoadFailed]，渲染进程退出时调 [onGone]。
 * 站点把整页跳去禁止扫描的提醒页也算没加载出来，原因是站点的原话
 */
internal abstract class SiteWebViewClient(pages: WebViews) : AppWebViewClient(pages) {
    /** 只管整页：页面里的图片、统计脚本这些没加载出来不影响 app 要做的事 */
    final override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
        if (!request.isForMainFrame) return
        Diagnostics.networkFailed(Diagnostics.place(request.url.toString()), "网页没加载出来：${error.description}（${error.errorCode}）")
        onLoadFailed(view, NETWORK_TROUBLE)
    }

    /** 在网络线程上调用，跳转以后的那一次请求也经过这里；整页跳去提醒页时转回主线程交出去，请求照常发 */
    final override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
        if (request.isForMainFrame && NodeSeek.scanBlocked(request.url.toString()) != null) onMainThread { onLoadFailed(view, NodeSeek.SCAN_WARNING) }
        return null
    }

    final override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
        onGone(view)
        return true
    }

    /** 页面没加载出来：网络出错（view 里是浏览器的出错页），或者站点把它跳去了提醒页；reason 是给用户看的原因 */
    protected abstract fun onLoadFailed(view: WebView, reason: String)

    /** 渲染进程没了，view 不能再用 */
    protected abstract fun onGone(view: WebView)
}

/** 站点网页 view 的加载：先领名额再打开；网页销毁前 [cancel]，还没领到名额的就不再发出 */
internal class PageLoader(private val view: WebView, private val scope: CoroutineScope, private val pacer: RequestPacer, private val work: SiteWork) {
    private var job: Job? = null

    fun load(url: String) = start { view.loadUrl(url) }

    fun reload() = start { view.reload() }

    fun cancel() {
        job?.cancel()
    }

    private fun start(go: () -> Unit) {
        job?.cancel()
        job = scope.launch(work) {
            pacer.acquire(work, page = true)
            go()
        }
    }
}

private val mainThread by lazy { Handler(Looper.getMainLooper()) }

/** 页面脚本在别的线程调用 bridge，用它把要做的事交给主线程 */
internal fun onMainThread(block: () -> Unit) {
    mainThread.post(block)
}
