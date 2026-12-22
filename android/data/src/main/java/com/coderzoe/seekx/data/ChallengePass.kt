package com.coderzoe.seekx.data

import android.os.SystemClock
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.net.SocketTimeoutException

/** 带着 Cloudflare 验证结论的回复头 */
private const val CF_MITIGATED = "cf-mitigated"

/**
 * 原生请求被 Cloudflare 拦下时过验证：隐藏网页在临时网页数据里打开被拦下的那个地址，开始前放进 cookies 当时的 Cookie，
 * 等 Cloudflare 的整页验证通过（要用户点时交给 [HumanVerification] 亮出来），通过后把网页里 Cookie 的变化合回 cookies；没通过时 cookies 不动。
 * 同一时间只过一次；排着队的请求发出以后已经过过一次的，跟着那一次的结果，不再打开。打开页面先领名额
 */
internal class ChallengePass(
    private val webViews: WebViews,
    private val pacer: RequestPacer,
    private val verification: HumanVerification,
    private val webData: WebData,
    private val cookies: SessionCookies,
) {
    private val lock = Mutex()
    private var last: Attempt? = null
    private var page: Page? = null

    /**
     * 在 sentAt（[SystemClock.elapsedRealtime]）发出的请求被拦下了：那之后已经过过一次的跟着那一次的结果，没有就打开 url 过一次。
     * 没过成时抛出带原因的 SiteError，用户取消时抛出 [VerificationCancelled]
     */
    suspend fun pass(url: String, sentAt: Long) = lock.withLock {
        val recent = last?.takeIf { it.endedAt > sentAt }
        val failure = if (recent != null) recent.failure else attempt(url)
        failure?.let { throw it }
    }

    /** 这个访问不再用了：正在过的验证停下 */
    suspend fun stop() = withContext(Dispatchers.Main) {
        page?.fail(ACCOUNT_SWITCHED)
    }

    /** 打开 url 过一次验证并记下结果：过了为 null，没过成时是原因 */
    private suspend fun attempt(url: String): Exception? {
        val failure = try {
            withContext(Dispatchers.Main) { verify(url) }
            null
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            e
        }
        last = Attempt(SystemClock.elapsedRealtime(), failure)
        return failure
    }

    private suspend fun verify(url: String) {
        webViews.ensureSiteReachable(PAGES_BLOCKED_CHALLENGE)
        val data = webData.page(PageUse.Challenge)
        try {
            data.open(cookies.cookies)
            val page = open(data.name)
            try {
                load(page, url)
                verification.pass(page)
            } finally {
                if (this.page === page) this.page = null
                page.destroy()
            }
            data.takeBack(cookies)
        } finally {
            data.close()
        }
    }

    private fun open(webData: String?): Page {
        val view = webViews.site(webData).apply {
            settings.loadsImagesAutomatically = false
            settings.blockNetworkImage = true
        }
        return Page(view).also { page ->
            view.webViewClient = Watcher(page)
            this.page = page
        }
    }

    /** 打开 url，等它第一次加载完；没加载出来时抛出带原因的 SiteError */
    private suspend fun load(page: Page, url: String) {
        val loaded = CompletableDeferred<Unit>()
        page.loading = loaded
        pacer.acquire(SiteWork.current(), page = true)
        page.view.loadUrl(url)
        withTimeoutOrNull(CHALLENGE_PAGE_LOAD_TIMEOUT_MS) { loaded.await() } ?: run {
            Diagnostics.networkFailed(Diagnostics.place(url), "过人机验证的网页等不到加载完")
            throw NeverReached(SocketTimeoutException("challenge page did not load"))
        }
    }

    /** 过的一次验证：什么时候结束的，没过成时的原因 */
    private class Attempt(val endedAt: Long, val failure: Exception?)

    /** 过验证的网页：验证状态和正在等的加载 */
    private class Page(override val view: WebView) : VerificationPage {
        val state = VerificationState()
        override val status: StateFlow<VerificationStatus> = state.status
        var loading: CompletableDeferred<Unit>? = null
        private var destroyed = false

        /** 没打开、没过成：正在等的加载和验证都结束，reason 是给用户看的原因 */
        fun fail(reason: String) {
            state.fail(reason)
            loading?.completeExceptionally(SiteError(reason))
        }

        fun destroy() {
            if (destroyed) return
            destroyed = true
            view.destroy()
        }
    }

    private inner class Watcher(private val page: Page) : SiteWebViewClient(webViews) {
        /** 正在加载的这一页整页的回复是不是 Cloudflare 的验证页：回复出错（验证页是 403 或 429）时 WebView 交出回复头，加载完时用掉 */
        private var challenged = false

        override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, errorResponse: WebResourceResponse) {
            if (!request.isForMainFrame) return
            challenged = NodeSeek.isChallenge(errorResponse.responseHeaders.entries.firstOrNull { it.key.equals(CF_MITIGATED, ignoreCase = true) }?.value)
        }

        /** 按这一页整页的回复报告样子，再算这次加载完成 */
        override fun onPageFinished(view: WebView, url: String) {
            page.state.report(if (challenged) VerificationStatus.FullPage else VerificationStatus.Passed)
            challenged = false
            page.loading?.complete(Unit)
        }

        override fun onLoadFailed(view: WebView, reason: String) = page.fail(reason)

        override fun onGone(view: WebView) = page.fail(PAGE_GONE)
    }
}
