package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.MyAccount
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.SignInReply
import com.coderzoe.seekx.core.SiteTokens
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Cookie

/** 自动登录时站点要两步验证码，给用户看的说明 */
private const val NEEDS_OTP = "需要输入两步验证码"

/** 自动登录时站点要求这次登录验证邮箱，给用户看的说明 */
private const val NEEDS_EMAIL = "需要验证邮箱"

/** 切换账号的结果 */
sealed interface SwitchResult {
    /** 换过去了 */
    data object Switched : SwitchResult

    /** 用户取消了人机验证，还是原来的账号 */
    data object Cancelled : SwitchResult

    /** 自动登录不了，要在登录页登录；note 是要告诉用户的原因，没有时为 null */
    data class NeedsLogin(val note: String?) : SwitchResult
}

/**
 * 登录：手机上记着的账号和当前是哪一个，登录、切换和退出，各账号记住的密码。
 * 原生登录（[SignIn]）收到的 Cookie 和站点令牌只在这次登录的内存里；在网页中登录和注册打开站点的网页，在登录专用的那套网页数据里（[WebData.signIn]）。
 * 登录成了，才把这次的站点 Cookie（带有效期）和令牌一次交给这个账号、记下账号；没登录成，账号和手机上记着的东西都不变。
 * WebView 不能分开多套时所有账号和登录都用默认那套，同一时间只有当前账号在手机上登录着
 */
class Login internal constructor(
    private val site: SiteClient,
    private val webViews: WebViews,
    private val webData: WebData,
    private val siteTokens: SiteTokenStore,
    private val pacer: RequestPacer,
    private val verification: HumanVerification,
    private val credentials: CredentialStore,
    private val sessionStore: SessionStore,
    private val pageInfo: PageInfoReader,
    private val scope: CoroutineScope,
) {
    val session: StateFlow<SessionState> = sessionStore.session

    /** 手机上记着的账号，按加进来的先后 */
    val accounts: StateFlow<List<SavedAccount>> = sessionStore.accounts

    /** 登录、退出、换账号时发出，这时用的 Cookie 已经换好 */
    val changes: SharedFlow<Unit> = sessionStore.loginChanged

    /** 登录着的账号刚失效时发出：站点页面说没登录，或者说登录的是别人 */
    val expired: SharedFlow<Unit> = sessionStore.expired

    init {
        removeUnowned()
    }

    /**
     * 开始一次登录，用完要调用它的 destroy；uid 是要重新登录的手机上记着的账号，不是时为 null。
     * 登录成功后，账号密码这一路登录的记住或忘掉这个账号的密码（用别的方式时不动），换成这个账号，再调 onLoggedIn
     */
    fun openSignIn(uid: Long?, onLoggedIn: () -> Unit): SignIn {
        val cookies = MemoryCookies(emptyList(), webData.cookies(webData.signIn))
        val session = site.openSignIn(cookies)
        return SignIn(
            site,
            session,
            verification.openTokens(webData.signIn),
            scope,
            knownDevice = { username -> carryDeviceToken(uid, username, session) },
        ) { account, submitted ->
            if (submitted != null) {
                val id = account.user.uid
                withContext(Dispatchers.IO) { if (submitted.remember) credentials.save(id, submitted.credentials) else credentials.clear(id) }
            }
            signedIn(account, cookies.current, session.tokens.current)
            onLoggedIn()
        }
    }

    /** 站点的登录、注册网页连不连得上站点：网页和原生请求不走同一条路时网页照手机的网络连，常常连不上，打开之前问一次，见 [WebViews.reachesSite] */
    suspend fun webSignInReachable(): Boolean = webViews.reachesSite()

    /**
     * 打开站点的登录或注册网页由用户自己操作，用完要调用它的 destroy；登录成功后把那套网页数据里站点的 Cookie 交给这个账号、换成它再调 onLoggedIn，
     * 交完清空登录专用的那套；网页意外退出时调 onGone
     */
    fun openWebSignIn(way: WebSignIn, onLoggedIn: () -> Unit, onGone: () -> Unit): WebSignInPage =
        WebSignInPage(webViews, scope, pacer, way, webData.signIn, prepare = webData::clearSignIn, onLoggedIn = { account ->
            scope.launch {
                signedIn(account, WebViewCookieJar(webData.cookies(webData.signIn)).siteCookies(), SiteTokens(null, null))
                webData.clearSignIn()
                onLoggedIn()
            }
        }, onGone = onGone)

    /**
     * 换成手机上记着的 uid 这个账号：WebView 能分开多套、它的登录也没失效时马上换过去；
     * 否则用记住的密码自动登录，要点人机验证时交给 [HumanVerification]，要验证码、密码不对、没记住密码、请求没发出去时返回要去登录页
     */
    suspend fun switchTo(uid: Long): SwitchResult {
        val account = sessionStore.account(uid) ?: return SwitchResult.NeedsLogin(null)
        val current = sessionStore.session.value.account?.uid == uid
        if (!account.expired && (current || webData.separate)) {
            if (!current) use(uid, account.webData)
            return SwitchResult.Switched
        }
        return autoSignIn(uid)
    }

    /**
     * 退出登录：不再记着当前账号，删掉它记住的密码、站点令牌和网页数据里的东西，换成剩下的第一个账号，后台让站点结束这次登录；本机的浏览历史、草稿、账号设置照旧留着。
     * WebView 不能分开多套时清空默认那套，再用记住的密码自动登录剩下的第一个，登录不了就留在没登录
     */
    fun logout() {
        val uid = sessionStore.session.value.account?.uid ?: return
        val removed = sessionStore.remove(uid, selectNext = webData.separate) ?: return
        credentials.clear(uid)
        siteTokens.discard(removed.webData)
        val leaving = site.use(sessionStore.webData)
        if (webData.separate) sessionStore.notifyLoginChanged()
        scope.launch {
            leaving.close()
            release(removed.webData)
            if (webData.separate) return@launch
            sessionStore.notifyLoginChanged()
            sessionStore.accounts.value.firstOrNull()?.let { autoSignIn(it.user.uid) }
        }
    }

    /**
     * 从手机上移除记着的 uid 这个账号：是当前账号时就是 [logout]；别的账号不再记着它，删掉它记住的密码、站点令牌和网页数据里的东西，后台让站点结束它的登录。
     * WebView 不能分开多套时别的账号在手机上没有登录
     */
    fun remove(uid: Long) {
        if (sessionStore.session.value.account?.uid == uid) return logout()
        val removed = sessionStore.remove(uid, selectNext = false) ?: return
        credentials.clear(uid)
        val own = removed.webData?.takeIf { webData.separate } ?: return
        siteTokens.discard(own)
        scope.launch { release(own) }
    }

    /** 清空 name 这套网页数据，清空前复制它发往站点时带的 Cookie，在后台带着让站点结束这次登录 */
    private suspend fun release(name: String?) {
        val cookies = WebViewCookieJar(webData.cookies(name)).copy()
        webData.empty(name)
        scope.launch(SiteWork.prefetch("让站点结束这次登录")) { endLogin(cookies) }
    }

    /** 带着 cookies 让站点结束这次登录，没成功只记日志 */
    private suspend fun endLogin(cookies: List<Cookie>) {
        val session = site.openInMemory(cookies)
        try {
            site.post(NodeSeek.signOutRequest(), on = session)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Diagnostics.failed("让站点结束这次登录", e)
        } finally {
            session.close()
        }
    }

    /** 删掉手机上记着的账号以外的记住的密码、站点令牌和网页数据；WebView 不能分开多套、又没登录时清空默认那套 */
    private fun removeUnowned() {
        val records = sessionStore.records()
        val owned = records.mapNotNullTo(HashSet()) { it.webData }
        credentials.removeAll(except = records.mapTo(HashSet()) { it.uid })
        siteTokens.removeAll(except = owned)
        webData.removeAll(except = owned)
        if (webData.separate || sessionStore.session.value.account != null) return
        siteTokens.discard(null)
        scope.launch { webData.empty(null) }
    }

    /** uid 这个账号记住的账号密码，没有时返回 null */
    suspend fun savedCredentials(uid: Long): Credentials? = withContext(Dispatchers.IO) { credentials.load(uid) }

    suspend fun forgetCredentials(uid: Long) = withContext(Dispatchers.IO) { credentials.clear(uid) }

    /** 用 uid 记住的账号密码自动登录，登录成了就换成它；站点要两步验证码、要验证邮箱、不让登录、请求没发出去时返回要去登录页 */
    private suspend fun autoSignIn(uid: Long): SwitchResult {
        val saved = savedCredentials(uid) ?: return SwitchResult.NeedsLogin(null)
        val signIn = openSignIn(uid) {}
        return try {
            when (signIn.password(saved.username, saved.password, remember = true)) {
                SignInReply.Done -> SwitchResult.Switched
                is SignInReply.TwoFactor -> SwitchResult.NeedsLogin(NEEDS_OTP)
                is SignInReply.Email -> SwitchResult.NeedsLogin(NEEDS_EMAIL)
            }
        } catch (e: VerificationCancelled) {
            SwitchResult.Cancelled
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            SwitchResult.NeedsLogin(e.userMessage())
        } finally {
            signIn.destroy()
        }
    }

    /** 要登录的是手机上记着的账号（名字是 username 的，或者要重新登录的 uid）时，把它上次的设备令牌带到这次登录，站点认得是同一台设备 */
    private fun carryDeviceToken(uid: Long?, username: String, session: WebSession) {
        val named = sessionStore.accounts.value.firstOrNull { it.user.name.equals(username, ignoreCase = true) }?.user?.uid
        val account = (named ?: uid)?.let(sessionStore::account) ?: return
        val security = siteTokens.read(account.webData).security ?: return
        session.tokens.update(session.tokens.current.copy(security = security))
    }

    /** 换成记着的 uid 这个账号，用它那套网页数据 */
    private fun use(uid: Long, name: String?) {
        val leaving = site.use(name)
        sessionStore.select(uid)
        sessionStore.notifyLoginChanged()
        scope.launch { leaving.close() }
    }

    /**
     * 登录成功：把这次登录的站点 Cookie（Set-Cookie 的写法，带有效期）和令牌一次交给 account。它原来就记在手机上时换掉它那套网页数据里的，
     * 新账号用一套新的（不能分开多套时都是默认那套）；记下账号、换成当前账号
     */
    private suspend fun signedIn(account: MyAccount, cookies: List<String>, tokens: SiteTokens) {
        val name = sessionStore.account(account.user.uid)?.webData ?: webData.newAccountData()
        WebViewCookieJar(webData.cookies(name)).replace(cookies)
        siteTokens.write(name, tokens)
        withContext(Dispatchers.Main) {
            val leaving = site.use(name)
            sessionStore.signIn(account.user, name)
            pageInfo.take(account)
            sessionStore.notifyLoginChanged()
            scope.launch { leaving.close() }
        }
    }
}
