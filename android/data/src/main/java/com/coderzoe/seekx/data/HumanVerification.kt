package com.coderzoe.seekx.data

import android.webkit.WebView
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.mapNotNull
import kotlinx.coroutines.flow.merge
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val CANCELLED = "人机验证已取消"

/** 用户取消了人机验证 */
internal class VerificationCancelled : SiteError(CANCELLED)

/** 在页面里求值：现在是不是 Cloudflare 的整页验证 */
internal const val CHALLENGE_TEST = "(!!window._cf_chl_opt || document.title.includes('Just a moment'))"

/** 人机验证页现在的样子 */
sealed interface VerificationStatus {
    /** 页面还在加载 */
    data object Loading : VerificationStatus

    /** 出了验证框 */
    data object Widget : VerificationStatus

    /** Cloudflare 的整页验证 */
    data object FullPage : VerificationStatus

    data object Passed : VerificationStatus

    /** 页面出了错，reason 是给用户看的原因 */
    data class Failed(val reason: String) : VerificationStatus
}

/** 验证页的状态：出错以后只有 [restart] 才离开出错 */
internal class VerificationState {
    private val state = MutableStateFlow<VerificationStatus>(VerificationStatus.Loading)
    val status: StateFlow<VerificationStatus> = state

    /** 页面报告它现在的样子，已经出错时不改 */
    fun report(status: VerificationStatus) {
        state.update { if (it is VerificationStatus.Failed) it else status }
    }

    fun fail(reason: String) {
        state.value = VerificationStatus.Failed(reason)
    }

    /** 页面重新加载 */
    fun restart() {
        state.value = VerificationStatus.Loading
    }
}

/** 要令牌时验证框还没给出新的 */
internal const val NOT_VERIFIED = "人机验证还没通过"

/**
 * 验证框页的验证状态：框里有还没用过的令牌才算通过。令牌用一次就作废，[take] 取走的记下来，
 * 框里还是它时不算通过，等框里换上新的才又算；出错以后只有 [restart] 才离开出错
 */
internal class VerificationToken {
    private val state = VerificationState()
    val status: StateFlow<VerificationStatus> = state.status
    private var current: String? = null
    private var used: String? = null

    /** 验证框画出来了：token 是框里的令牌，还没有时为空 */
    fun report(token: String) {
        current = token.takeIf { it.isNotEmpty() }
        state.report(if (current != null && current != used) VerificationStatus.Passed else VerificationStatus.Widget)
    }

    /** 取走框里还没用过的令牌，验证重新开始；没有时为 null */
    fun take(): String? {
        val token = current?.takeIf { it != used } ?: return null
        used = token
        state.restart()
        return token
    }

    fun fail(reason: String) = state.fail(reason)
}

/** 要过人机验证的站点网页，[view] 放进界面验证才能运行 */
interface VerificationPage {
    val view: WebView
    val status: StateFlow<VerificationStatus>
}

/** 站点的 Cloudflare 人机验证：接口要的验证令牌（[openTokens]）和隐藏网页碰到的整页验证都交给这里 */
class HumanVerification internal constructor(private val webViews: WebViews) {
    private val attachedPages = MutableStateFlow<List<VerificationPage>>(emptyList())
    private val askingPages = MutableStateFlow<List<VerificationPage>>(emptyList())
    private val cancels = MutableSharedFlow<VerificationPage>(extraBufferCapacity = 1)

    /** 正在跑的验证页，界面都要挂上 */
    val attached: StateFlow<List<VerificationPage>> = attachedPages

    /** 等了一会儿还没通过、要用户点的验证页，界面亮出第一个 */
    val asking: StateFlow<List<VerificationPage>> = askingPages

    /** 给当前账号的表单（发邮箱验证码、改密码）打开一份验证令牌，验证马上在后台开始，用完关掉 */
    fun openTokens(): VerificationTokens = openTokens(webViews.current)

    /** 打开一份验证令牌，验证框的网页建在 webData 这套网页数据上（登录用登录专用的那套） */
    internal fun openTokens(webData: String?): VerificationTokens = VerificationTokens(this, webData)

    /** 用户取消了 page 的验证 */
    fun cancel(page: VerificationPage) {
        cancels.tryEmit(page)
    }

    internal fun tokenPage(webData: String?) = TokenPage(webViews, webData)

    internal fun attach(page: VerificationPage) {
        attachedPages.update { it + page }
    }

    internal fun detach(page: VerificationPage) {
        attachedPages.update { it - page }
    }

    /** 等 page 通过验证，等了 [VERIFICATION_QUIET_MS] 还没通过就交给界面亮出来；出错时抛出带原因的 SiteError，用户取消时抛出 [VerificationCancelled] */
    internal suspend fun pass(page: VerificationPage) {
        if (page.status.value == VerificationStatus.Passed) return
        val attachedHere = page !in attachedPages.value
        if (attachedHere) attach(page)
        try {
            coroutineScope {
                val reveal = launch {
                    delay(VERIFICATION_QUIET_MS)
                    askingPages.update { it + page }
                }
                val outcome = merge(
                    page.status.mapNotNull { status ->
                        when (status) {
                            VerificationStatus.Passed -> Outcome.Passed
                            is VerificationStatus.Failed -> Outcome.Failed(status.reason)
                            else -> null
                        }
                    },
                    cancels.filter { it === page }.map { Outcome.Cancelled },
                ).first()
                reveal.cancel()
                when (outcome) {
                    Outcome.Passed -> Unit
                    Outcome.Cancelled -> throw VerificationCancelled()
                    is Outcome.Failed -> throw SiteError(outcome.reason)
                }
            }
        } finally {
            askingPages.update { it - page }
            if (attachedHere) detach(page)
        }
    }

    private sealed interface Outcome {
        data object Passed : Outcome

        data object Cancelled : Outcome

        data class Failed(val reason: String) : Outcome
    }
}

/** 发邮箱验证码这类接口要的验证令牌：打开时验证就在后台开始，用的时候多半已经通过；用完 [close] */
class VerificationTokens internal constructor(private val verification: HumanVerification, private val webData: String?) : AutoCloseable {
    private var page = start()

    /** 取一个令牌，页面出过错时换一个新的；取消、出错时抛出带原因的 SiteError */
    internal suspend fun take(): String = withContext(Dispatchers.Main) {
        if (page.status.value is VerificationStatus.Failed) {
            stop(page)
            page = start()
        }
        verification.pass(page)
        page.take()
    }

    override fun close() {
        stop(page)
    }

    private fun start(): TokenPage = verification.tokenPage(webData).also(verification::attach)

    private fun stop(page: TokenPage) {
        verification.detach(page)
        page.destroy()
    }
}
