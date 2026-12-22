package com.coderzoe.seekx.data

import android.content.Context
import android.os.SystemClock
import android.webkit.WebSettings
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.SiteAddress
import com.coderzoe.seekx.core.SiteRequest
import com.coderzoe.seekx.core.SiteTokens
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.CookieJar
import okhttp3.Headers
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.concurrent.TimeUnit

private const val HTTP_NOT_FOUND = 404
private const val HTML_ACCEPT = "text/html,application/xhtml+xml,*/*;q=0.8"
private const val JSON_ACCEPT = "application/json, text/plain, */*"

/** 过了人机验证、再发一次还被 Cloudflare 拦下时给用户看的说明 */
private const val STILL_CHALLENGED = "站点仍要求人机验证，请稍后再试"

/** 站点的一次回复。challenged 表示是 Cloudflare 的验证页，location 是要跳转去的地址 */
internal class SiteReply(val code: Int, val text: String, val challenged: Boolean, val location: String?, val headers: Headers)

/**
 * 一个身份的访问：它收发的 Cookie、发写请求要带的站点令牌、带这份 Cookie 的请求客户端，和被 Cloudflare 拦下时过验证的 [ChallengePass]。
 * 账号的访问 Cookie 和令牌存在账号记录里；一次原生登录的访问都只在内存里，登录成了由 [Login] 交给账号。challenge 为 null 的访问被拦下时不过验证
 */
internal class WebSession(val cookies: SessionCookies, val tokens: SessionTokens, val http: OkHttpClient, private val challenge: ChallengePass?) {
    val noRedirects: OkHttpClient by lazy { http.newBuilder().followRedirects(false).followSslRedirects(false).build() }

    /** 换了账号或登录结束了，这个访问不再用了 */
    @Volatile var closed = false
        private set

    /** 在 sentAt（[SystemClock.elapsedRealtime]）发出的请求被 Cloudflare 拦下了：打开 url 过验证；这个访问不再用了、或者不过验证时抛出 */
    suspend fun pass(url: String, sentAt: Long) {
        if (closed) throw SiteError(ACCOUNT_SWITCHED)
        (challenge ?: throw SiteError(STILL_CHALLENGED)).pass(url, sentAt)
    }

    /** 不再用这个访问：之后的写请求不再发出，正在过的验证停下 */
    suspend fun close() {
        closed = true
        challenge?.stop()
    }
}

/**
 * 访问站点：读和写都由 app 直接发，带上站点网页发同样请求时浏览器会带的请求头；被 Cloudflare 拦下时在临时网页里过验证，过了再发一次。
 * 每个请求发出前都先领名额。默认用当前身份的访问（[session]），原生登录时用这次登录自己的访问（[openSignIn]）；一个请求从发出到收到 Cookie 都用发出时的那一个
 */
internal class SiteClient(
    private val context: Context,
    private val webViews: WebViews,
    private val webData: WebData,
    private val sessionStore: SessionStore,
    private val pacer: RequestPacer,
    private val verification: HumanVerification,
    private val connections: Connections,
) {
    /** WebView 自己的浏览器标识，原生请求也带它 */
    val userAgent: String by lazy { WebSettings.getDefaultUserAgent(context) }

    /**
     * 各个访问共用的连接和设置，Cookie 由每个访问自己加上：走哪条路（直连、App 代理、系统网络）交给 [Connections]；浏览器标识和语言照 WebView；
     * 站点把请求跳去禁止扫描的提醒页时不跟过去，报站点的原话
     */
    private val base: OkHttpClient by lazy {
        connections.applyTo(OkHttpClient.Builder())
            .connectTimeout(SITE_CONNECT_TIMEOUT_MS, TimeUnit.MILLISECONDS)
            .readTimeout(SITE_READ_TIMEOUT_MS, TimeUnit.MILLISECONDS)
            .addInterceptor { chain ->
                chain.proceed(chain.request().newBuilder().header("User-Agent", userAgent).header("Accept-Language", deviceAcceptLanguage()).build())
            }
            .addNetworkInterceptor { chain ->
                val response = chain.proceed(chain.request())
                if (NodeSeek.scanBlocked(response.header("Location")) != null) {
                    response.close()
                    throw SiteError(NodeSeek.SCAN_WARNING)
                }
                response
            }
            .build()
    }

    /** 当前身份的访问，换账号时整个换掉 */
    @Volatile var session: WebSession = open(sessionStore.session.value.account?.uid)
        private set

    /** 当前身份的请求客户端 */
    val http: OkHttpClient get() = session.http

    /** 换成 owner 的访问（账号的 uid，null 是没登录）：之后的请求都用它；返回原来那个访问，由调用的地方关掉 */
    fun use(owner: Long?): WebSession {
        val old = session
        session = open(owner)
        return old
    }

    /** 一次原生登录自己的访问：Cookie 和令牌都只在内存里，登录结束跟着消失，用完由调用的地方关掉 */
    fun openSignIn(): WebSession = MemoryCookies().let { session(it, SessionTokens.inMemory(), challenge(it)) }

    /** 只带着 cookies 的访问：Cookie 和令牌都只在内存里，被 Cloudflare 拦下时不过验证；用完由调用的地方关掉 */
    fun openInMemory(cookies: List<SiteCookie>): WebSession = session(MemoryCookies(cookies), SessionTokens.inMemory(), challenge = null)

    /** 发往站点以外（NodeImage 图床、开奖用的 drand）的请求客户端：带上 cookies 里该带的、收下回复里的，为 null 时一概不带不收 */
    fun outside(cookies: SessionCookies?): OkHttpClient = base.newBuilder().cookieJar(cookies ?: CookieJar.NO_COOKIES).build()

    private fun open(owner: Long?): WebSession {
        val cookies = AccountCookies(owner, sessionStore)
        val tokens = owner?.let(sessionStore::account)?.let { account -> SessionTokens(account.tokens) { sessionStore.updateTokens(account.uid, it) } }
        return session(cookies, tokens ?: SessionTokens.inMemory(), challenge(cookies))
    }

    private fun session(cookies: SessionCookies, tokens: SessionTokens, challenge: ChallengePass?) =
        WebSession(cookies, tokens, base.newBuilder().cookieJar(cookies).build(), challenge)

    private fun challenge(cookies: SessionCookies) = ChallengePass(webViews, pacer, verification, webData, cookies)


    /** 读取一个地址，在后台线程用 parse 解析。on 是用哪个访问读，默认当前这个 */
    suspend fun <T> read(address: SiteAddress, on: WebSession = session, parse: (String) -> T): T {
        val text = get(address, on)
        return withContext(Dispatchers.Default) { parse(text) }
    }

    /** 依次读取几个地址，在后台线程把它们的内容一起交给 parse，顺序和 addresses 一样 */
    suspend fun <T> read(addresses: List<SiteAddress>, parse: (List<String>) -> T): T {
        val on = session
        val texts = addresses.map { get(it, on) }
        return withContext(Dispatchers.Default) { parse(texts) }
    }

    /** 这个地址跳转去哪里，不跟着跳；没有跳转或页面不存在时返回 null */
    suspend fun redirectTarget(address: SiteAddress.Page): String? {
        val on = session
        val reply = exchange(on, on.noRedirects, request(address), READ_RETRIES, page = true)
        return when {
            reply.location != null -> reply.location
            reply.code == HTTP_NOT_FOUND || reply.code in 200..299 -> null
            else -> throw SiteError("站点暂时无法访问")
        }
    }

    /** 发写请求，返回站点的回复，由调用的地方解析。on 是用哪个访问发，默认当前这个 */
    suspend fun post(request: SiteRequest, on: WebSession = session): String = send(request, on).text

    /**
     * 和 [post] 一样发写请求，连状态码一起返回，给按状态码判断成没成的写操作用。照站点网页带上请求头、签名和令牌，回复里给了新令牌就存下；
     * 被限速拒绝时不重发；轮到它时这个访问已经不用了就不发出
     */
    suspend fun send(request: SiteRequest, on: WebSession = session): SiteReply {
        val url = NodeSeek.BASE_URL + request.path
        val stored = on.tokens.current
        val headers = NodeSeek.PAGE_HEADERS + request.headers + signature(request, url) + NodeSeek.tokenHeaders(request.tokens, stored)
        val post = Request.Builder().url(url).post(payload(request).sentOnce()).apply { headers.forEach { (name, value) -> header(name, value) } }.build()
        val reply = exchange(on, on.http, post, retries = 0, page = false)
        NodeSeek.renewedTokens(request.tokens, stored) { reply.headers[it] }?.let(on.tokens::update)
        return reply
    }

    private suspend fun get(address: SiteAddress, on: WebSession): String {
        val headers = if (address.signed) mapOf(NodeSeek.SIGN_HEADER to NodeSeek.requestSign("GET", address.url, userAgent, "")) else emptyMap()
        return body(exchange(on, on.http, request(address, headers), READ_RETRIES, page = address is SiteAddress.Page))
    }

    /**
     * 发出去，page 表示打开的是网页；被 Cloudflare 拦下时由 on 打开这个地址过验证，过了再发一次，还被拦下就报错。
     * 被站点限速拒绝时让名额减速再发，最多 retries 次
     */
    private suspend fun exchange(on: WebSession, client: OkHttpClient, request: Request, retries: Int, page: Boolean): SiteReply {
        val sentAt = SystemClock.elapsedRealtime()
        val reply = limited(retries) { execute(on, client, request, page) }
        if (!reply.challenged) return reply
        on.pass(request.url.toString(), sentAt)
        return limited(retries) { execute(on, client, request, page) }.also { if (it.challenged) throw SiteError(STILL_CHALLENGED) }
    }

    /** 读到的正文。页面不存在时抛出 [PageGone]，站点说了不接受的原因时抛出带原话的 SiteRefusal */
    private fun body(reply: SiteReply): String = when {
        reply.code in 200..299 -> reply.text
        reply.code == HTTP_NOT_FOUND -> throw PageGone("页面不存在")
        else -> throw NodeSeek.refusal(reply.text) ?: SiteError("站点暂时无法访问")
    }

    /** 发出去，被站点限速拒绝时让名额减速再发，最多 retries 次，还不行就报站点繁忙；Cloudflare 的验证页不算限速 */
    private suspend fun limited(retries: Int, send: suspend () -> SiteReply): SiteReply {
        repeat(retries + 1) {
            val reply = send()
            if (reply.challenged || !NodeSeek.isRateLimited(reply.code)) return reply
            pacer.refused()
            Diagnostics.rateLimited(SiteWork.current().name, pacer.currentRate)
        }
        throw SiteBusy()
    }

    /** 领到名额再发原生请求，page 表示打开的是网页；领到时 on 已经不用了的写请求不发出 */
    private suspend fun execute(on: WebSession, client: OkHttpClient, request: Request, page: Boolean): SiteReply {
        pacer.acquire(SiteWork.current(), page)
        if (on.closed && request.method == "POST") throw SiteError(ACCOUNT_SWITCHED)
        return client.call(request) { response ->
            val body = response.body.string()
            SiteReply(
                code = response.code,
                text = body,
                challenged = NodeSeek.isChallenge(response.header("cf-mitigated")),
                location = response.header("Location").takeIf { response.isRedirect },
                headers = response.headers,
            )
        }
    }

    /** 读网页时和浏览器一样要 HTML，读接口时要 JSON */
    private fun request(address: SiteAddress, headers: Map<String, String> = emptyMap()): Request {
        val accept = when (address) {
            is SiteAddress.Page -> HTML_ACCEPT
            is SiteAddress.Api -> JSON_ACCEPT
        }
        return Request.Builder().url(address.url).header("Accept", accept).apply { headers.forEach { (name, value) -> header(name, value) } }.build()
    }

    /** 要带签名的写请求照网页算：请求方法、完整地址、浏览器标识、请求内容 */
    private fun signature(request: SiteRequest, url: String): Map<String, String> =
        if (request.signed) mapOf(NodeSeek.SIGN_HEADER to NodeSeek.requestSign("POST", url, userAgent, request.body.orEmpty())) else emptyMap()

    /** 写请求的内容：JSON 照网页不带字符集；表单照网页的 FormData，字段按顺序，最后是文件 */
    private fun payload(request: SiteRequest): RequestBody {
        val form = request.form ?: return request.body.orEmpty().toByteArray().toRequestBody(NodeSeek.JSON_TYPE.toMediaType())
        return MultipartBody.Builder().setType(MultipartBody.FORM).apply {
            form.fields.forEach { (name, value) -> addFormDataPart(name, value) }
            addFormDataPart(form.file.field, form.file.name, form.file.bytes.toRequestBody(form.file.type.toMediaType()))
        }.build()
    }
}

/** 一个访问用的站点令牌：账号的换了新令牌就存进账号记录，一次登录的只留在这次登录的内存里，登录成了才交给账号 */
internal class SessionTokens(initial: SiteTokens, private val save: (SiteTokens) -> Unit) {
    @Volatile var current: SiteTokens = initial
        private set

    fun update(next: SiteTokens) {
        current = next
        save(next)
    }

    companion object {
        /** 只在内存里的一份，开始时什么令牌都没有 */
        fun inMemory() = SessionTokens(SiteTokens()) {}
    }
}
