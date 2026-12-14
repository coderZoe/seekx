package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.MyAccount
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.SignInReply
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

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
 * 每次登录都在一套新的网页数据里进行（WebView 不能分开多套时用默认那套），这次登录的请求都在这一套上由 app 直接发（[SignIn]），
 * 登录成功后看是哪个账号，这套就给它；在网页中登录和注册打开站点的网页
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

    /**
     * 开始一次登录，用完要调用它的 destroy；uid 是要重新登录的手机上记着的账号，不是时为 null。
     * 登录成功后，账号密码这一路登录的记住或忘掉这个账号的密码（用别的方式时不动），换成这个账号，再调 onLoggedIn
     */
    fun openSignIn(uid: Long?, onLoggedIn: () -> Unit): SignIn {
        val session = site.open(webData.create())
        return SignIn(
            site,
            session,
            verification.openTokens(),
            knownDevice = { username -> carryDeviceToken(uid, username, session) },
            onUnused = { discard(session) },
        ) { account, submitted ->
            if (submitted != null) {
                val id = account.user.uid
                withContext(Dispatchers.IO) { if (submitted.remember) credentials.save(id, submitted.credentials) else credentials.clear(id) }
            }
            withContext(Dispatchers.Main) { signedIn(account, session) }
            onLoggedIn()
        }
    }

    /** 站点的登录、注册网页连不连得上站点：网页和原生请求不走同一条路时网页照手机的网络连，常常连不上，打开之前问一次，见 [WebViews.reachesSite] */
    suspend fun webSignInReachable(): Boolean = webViews.reachesSite()

    /** 打开站点的登录或注册网页由用户自己操作，用完要调用它的 destroy；登录成功后换成这个账号再调 onLoggedIn，网页意外退出时调 onGone */
    fun openWebSignIn(way: WebSignIn, onLoggedIn: () -> Unit, onGone: () -> Unit): WebSignInPage {
        val name = webData.create()
        return WebSignInPage(webViews, scope, pacer, way, name, onUnused = { name?.let(webData::discard) }, onLoggedIn = { account ->
            signedIn(account, site.open(name))
            onLoggedIn()
        }, onGone = onGone)
    }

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
     * 退出登录：只退当前账号，不再记着它，连同它那套网页数据和记住的密码；本机的浏览历史、草稿、账号设置照旧留着，后台让站点结束这次登录。
     * WebView 能分开多套时马上换成剩下的第一个账号；不能时清掉默认那套的 Cookie，再用记住的密码自动登录剩下的第一个，登录不了就留在没登录
     */
    fun logout() {
        val uid = sessionStore.session.value.account?.uid ?: return
        val removed = sessionStore.remove(uid, selectNext = webData.separate) ?: return
        val leaving = site.use(site.open(sessionStore.webData))
        if (webData.separate) sessionStore.notifyLoginChanged()
        scope.launch {
            endLogin(leaving)
            leaving.close()
            withContext(Dispatchers.IO) { credentials.clear(uid) }
            if (webData.separate) {
                removed.webData?.let(webData::discard)
            } else {
                leaving.cookies.clear()
                sessionStore.notifyLoginChanged()
                sessionStore.accounts.value.firstOrNull()?.let { autoSignIn(it.user.uid) }
            }
        }
    }

    /**
     * 从手机上移除记着的 uid 这个账号：是当前账号时就是 [logout]；别的账号和退出登录一样，不再记着它，连同它那套网页数据和记住的密码，
     * 后台让站点结束它的登录。WebView 不能分开多套时别的账号没有自己的登录，不用结束
     */
    fun remove(uid: Long) {
        if (sessionStore.session.value.account?.uid == uid) return logout()
        val removed = sessionStore.remove(uid, selectNext = false) ?: return
        val own = removed.webData?.takeIf { webData.separate }
        scope.launch {
            if (own != null) {
                val leaving = site.open(own)
                endLogin(leaving)
                leaving.close()
                webData.discard(own)
            }
            withContext(Dispatchers.IO) { credentials.clear(uid) }
        }
    }

    /** 让站点结束 session 这一套网页数据上的登录，没成功只记日志：本机已经不记着这个账号了 */
    private suspend fun endLogin(session: WebSession) {
        try {
            site.post(NodeSeek.signOutRequest(), on = session)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Diagnostics.failed("让站点结束这次登录", e)
        }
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

    /** 要登录的是手机上记着的账号（名字是 username 的，或者要重新登录的 uid）时，把它那套网页数据的设备令牌带到这次登录，站点认得是同一台设备 */
    private fun carryDeviceToken(uid: Long?, username: String, session: WebSession) {
        val named = sessionStore.accounts.value.firstOrNull { it.user.name.equals(username, ignoreCase = true) }?.user?.uid
        val account = (named ?: uid)?.let(sessionStore::account) ?: return
        if (account.webData == session.webData) return
        val security = siteTokens.read(account.webData).security ?: return
        siteTokens.write(session.webData, siteTokens.read(session.webData).copy(security = security))
    }

    /** 换成记着的 uid 这个账号，用它那套网页数据 */
    private fun use(uid: Long, name: String?) {
        val leaving = site.use(site.open(name))
        sessionStore.select(uid)
        sessionStore.notifyLoginChanged()
        scope.launch { leaving.close() }
    }

    /** 登录成功：account 在 session 这套网页数据里登录着，记在本机、换成当前账号，它原来那一套不再用 */
    private fun signedIn(account: MyAccount, session: WebSession) {
        session.cookies.flush()
        val leaving = site.use(session)
        sessionStore.signIn(account.user, session.webData)?.let(webData::discard)
        pageInfo.take(account)
        sessionStore.notifyLoginChanged()
        scope.launch { leaving.close() }
    }

    /** 没登录成的一次：关掉这套网页数据上的访问，不再用这套网页数据 */
    private fun discard(session: WebSession) {
        scope.launch {
            session.close()
            session.webData?.let(webData::discard)
        }
    }
}
