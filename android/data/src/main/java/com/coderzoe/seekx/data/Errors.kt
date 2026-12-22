package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.SiteRefusal
import com.coderzoe.seekx.core.UnreadableReply
import java.io.IOException
import java.net.ConnectException
import java.net.NoRouteToHostException
import java.net.UnknownHostException
import javax.net.ssl.SSLHandshakeException
import javax.net.ssl.SSLPeerUnverifiedException
import kotlinx.coroutines.CancellationException

/** 这个操作要先登录 */
internal class LoginRequiredException(message: String) : Exception(message)

/** 一件事没做成：what 是这件事，cause 是没做成的原因 */
internal class Failure(val what: String, cause: Throwable) : Exception(cause)

/** 做 block，没做成时包成 [Failure]，给用户看的说明前面带上这件事的名字 */
internal suspend fun <T> failing(what: String, block: suspend () -> T): T = try {
    block()
} catch (e: CancellationException) {
    throw e
} catch (e: Exception) {
    throw Failure(what, e)
}

/** 访问站点失败，message 可以直接给用户看 */
internal open class SiteError(message: String) : IOException(message)

/** 页面不存在，或者已经没有查看权限 */
internal class PageGone(message: String) : SiteError(message)

/** 请求太快，站点一再拒绝 */
internal class SiteBusy : SiteError("站点繁忙，稍后再试")

/** 转出星辰的请求没等到站点的回话，站点可能已经转了 */
internal class TransferUnanswered : SiteError("没收到站点的回复，请先到星辰记录里核对")

/** 照网页先在本机做的检查没过，message 是网页的原话 */
internal class CheckFailed(message: String) : Exception(message)

/** 图床或要上传的图片出了问题，message 可以直接给用户看 */
internal class ImageError(message: String) : Exception(message)

/** NodeImage 的登录失效了，要重新授权 */
internal class ImageLoginRequired : Exception("NodeImage 登录已失效，请重新授权")

/** 内容已经不存在或者没有查看权限，重试也没用 */
val Throwable.isGone: Boolean get() = this is PageGone

/** 转出星辰的请求没等到站点的回话，转没转说不准 */
val Throwable.isUnanswered: Boolean get() = this is TransferUnanswered

/** 做 send（发转出星辰的请求、看站点收下没有），没等到站点的回话时抛出 [TransferUnanswered] */
internal suspend fun transferring(send: suspend () -> Unit) = try {
    send()
} catch (e: Exception) {
    throw if (e.leavesUnknown) TransferUnanswered() else e
}

/** 站点收没收到说不准：请求发出去以后断了，或者回复读不懂。站点回了话的是准的，没连上、没握完手的肯定没发出去 */
private val Throwable.leavesUnknown: Boolean
    get() = when (this) {
        is SiteError, is UnknownHostException, is ConnectException, is NoRouteToHostException, is SSLHandshakeException, is SSLPeerUnverifiedException -> false
        else -> this is IOException || this is UnreadableReply
    }

/** 网页的渲染进程意外退出时给用户看的说明，见 [SiteWebViewClient] */
internal const val PAGE_GONE = "网页意外退出，请重试"

/** 被站点要求整页验证，过验证的网页照手机的网络连不上站点（直连只管原生请求；WebView 不支持设代理时网页走不了 App 代理） */
internal const val PAGES_BLOCKED_CHALLENGE = "网页连不上站点，过不了整页验证，请在手机上开代理后再试"

/** 绑 Telegram，放登录组件的站点网页照手机的网络连不上站点 */
internal const val PAGES_BLOCKED_TELEGRAM = "网页连不上站点，绑不了 Telegram，请在手机上开代理后再试"

/** 绑 Telegram 时，登录组件在 [TELEGRAM_PAGE_TIMEOUT_MS] 内没把授权页交出来 */
internal const val TELEGRAM_UNREACHABLE = "连不上 Telegram，请检查网络后再试"

/** 网络出错时给用户看的说明 */
internal const val NETWORK_TROUBLE = "网络连接异常"

/** 换账号前发起、换完才轮到的写请求不再发出，给用户看的说明 */
internal const val ACCOUNT_SWITCHED = "已经换了账号，没有发出"

/** 站点的回复读不懂时给用户看的说明 */
private const val UNREADABLE = "站点返回异常"

/** 给用户看的错误说明，只说一句结果：带着的说明、网络出错、回复读不懂，或者哪件事没做成 */
fun Throwable.userMessage(): String = when {
    this is Failure -> cause?.takeIf { it.explainsItself }?.userMessage() ?: "${what}失败"
    carriesMessage -> message.orEmpty()
    this is IOException -> NETWORK_TROUBLE
    this is UnreadableReply -> UNREADABLE
    else -> "出错了"
}

/** 带着给用户看的说明 */
private val Throwable.carriesMessage: Boolean
    get() = this is SiteRefusal || this is CheckFailed || this is LoginRequiredException || this is SiteError || this is ImageError || this is ImageLoginRequired

/** 自己就说得清怎么了，包在 [Failure] 里时说它自己的：带着说明，或者网络出错 */
private val Throwable.explainsItself: Boolean get() = carriesMessage || this is IOException
