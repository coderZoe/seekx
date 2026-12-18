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
 * 登录：手机上记着的账号和当前是哪一个，登录、切换和退出，各账号记住的密码。每个账号的登录（站点的 Cookie 和站点令牌）存在它的账号记录里（[SessionStore]）。
 * 原生登录（[SignIn]）的 Cookie 和令牌只在这次登录的内存里；在网页中登录和注册打开站点的网页，在借来的登录那套临时网页数据里。
 * 登录成了，才把这次的 Cookie 和令牌连同账号一次记下；没登录成，手机上什么都不变
 */
class Login internal constructor(
    private val site: SiteClient,
    private val webViews: WebViews,
    private val webData: WebData,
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
     * 登录成功后换成这个账号，账号密码这一路登录的再记住或忘掉这个账号的密码（用别的方式时不动），最后调 onLoggedIn
     */
    fun openSignIn(uid: Long?, onLoggedIn: () -> Unit): SignIn {
        val session = site.openSignIn()
        return SignIn(
            site,
            session,
            verification.openTokens(),
            scope,
            knownDevice = { username -> carryDeviceToken(uid, username, session) },
        ) { account, submitted ->
            signedIn(account, session.cookies.cookies, session.tokens.current)
            if (submitted != null) {
                val id = account.user.uid
                withContext(Dispatchers.IO) { if (submitted.remember) credentials.save(id, submitted.credentials) else credentials.clear(id) }
            }
            onLoggedIn()
        }
    }

    /** 站点的登录、注册网页连不连得上站点：网页和原生请求不走同一条路时网页照手机的网络连，常常连不上，打开之前问一次，见 [WebViews.reachesSite] */
    suspend fun webSignInReachable(): Boolean = webViews.reachesSite()

    /**
     * 打开站点的登录或注册网页由用户自己操作，用完要调用它的 destroy；uid 是要重新登录的手机上记着的账号，不是时为 null，
     * 网页开始时放进它存着的令牌，站点认得是同一台设备。登录成功后连同网页里的 Cookie 和令牌换成这个账号再调 onLoggedIn，网页意外退出时调 onGone
     */
    fun openWebSignIn(way: WebSignIn, uid: Long?, onLoggedIn: () -> Unit, onGone: () -> Unit): WebSignInPage {
        val seed = uid?.let(sessionStore::account)?.tokens ?: SiteTokens()
        return WebSignInPage(webViews, scope, pacer, way, webData.page(PageUse.SignIn), seed, onLoggedIn = { account, cookies, tokens ->
            signedIn(account, cookies, tokens)
            onLoggedIn()
        }, onGone = onGone)
    }

    /**
     * 换成手机上记着的 uid 这个账号：它的登录没失效时马上换过去；失效了用记住的密码自动登录，要点人机验证时交给 [HumanVerification]，
     * 要验证码、密码不对、没记住密码、请求没发出去时返回要去登录页
     */
    suspend fun switchTo(uid: Long): SwitchResult {
        val account = sessionStore.account(uid) ?: return SwitchResult.NeedsLogin(null)
        if (account.expired) return autoSignIn(uid)
        if (sessionStore.session.value.account?.uid != uid) use(uid)
        return SwitchResult.Switched
    }

    /** 退出登录：就是从手机上移除当前账号，见 [remove] */
    fun logout() {
        sessionStore.session.value.account?.uid?.let(::remove)
    }

    /**
     * 从手机上移除记着的 uid 这个账号：删掉它记住的密码，再不再记着它，它的登录跟着一起没了；本机的浏览历史、草稿、账号设置照旧留着。
     * 是当前账号时换成剩下的第一个，没有了就是没登录。后台带着它的 Cookie 让站点结束这次登录
     */
    fun remove(uid: Long) {
        val current = sessionStore.session.value.account?.uid == uid
        credentials.clear(uid)
        val removed = sessionStore.remove(uid) ?: return
        if (current) {
            val leaving = site.use(sessionStore.session.value.account?.uid)
            sessionStore.notifyLoginChanged()
            scope.launch { leaving.close() }
        }
        scope.launch(SiteWork.prefetch("让站点结束这次登录")) { endLogin(removed.cookies) }
    }

    /** uid 这个账号记住的账号密码，没有时返回 null */
    suspend fun savedCredentials(uid: Long): Credentials? = withContext(Dispatchers.IO) { credentials.load(uid) }

    suspend fun forgetCredentials(uid: Long) = withContext(Dispatchers.IO) { credentials.clear(uid) }

    /** 带着 cookies 让站点结束这次登录，没成功只记日志 */
    private suspend fun endLogin(cookies: List<SiteCookie>) {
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
        val security = (named ?: uid)?.let(sessionStore::account)?.tokens?.security ?: return
        session.tokens.update(session.tokens.current.copy(security = security))
    }

    /** 换成记着的 uid 这个账号 */
    private fun use(uid: Long) {
        sessionStore.select(uid)
        val leaving = site.use(uid)
        sessionStore.notifyLoginChanged()
        scope.launch { leaving.close() }
    }

    /** 登录成功：account 带着这次登录的 cookies 和 tokens 记下来（原来就记着的换上这次的登录），换成当前账号 */
    private suspend fun signedIn(account: MyAccount, cookies: List<SiteCookie>, tokens: SiteTokens) = withContext(Dispatchers.Main) {
        sessionStore.signIn(account.user, cookies.filter(SiteCookie::isSite), tokens)
        val leaving = site.use(account.user.uid)
        pageInfo.take(account)
        sessionStore.notifyLoginChanged()
        scope.launch { leaving.close() }
    }
}
