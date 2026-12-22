package com.coderzoe.seekx.data

import android.content.Context
import android.webkit.WebView
import com.coderzoe.seekx.core.EmailCodeUse
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.OtpSecret
import com.coderzoe.seekx.core.SignInRecord
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

private const val LOGIN_MESSAGE = "登录后才能管理账号与安全"

/** 两步验证开没开 */
sealed interface TwoFactor {
    /** 还不知道：还没取过，或者正在取 */
    data object Unknown : TwoFactor

    /** 没取到，reason 是给用户看的原因 */
    class Failed internal constructor(val reason: String) : TwoFactor

    data object On : TwoFactor

    data object Off : TwoFactor
}

/** 绑定的邮箱知道没有 */
sealed interface BoundEmail {
    /** 还不知道：还没读过，或者正在读 */
    data object Unknown : BoundEmail

    /** 没读到，reason 是给用户看的原因 */
    class Failed internal constructor(val reason: String) : BoundEmail

    /** 知道了，没绑定时 address 为 null */
    data class Known internal constructor(val address: String?) : BoundEmail
}

/** 绑没绑 Telegram 知道没有 */
sealed interface BoundTelegram {
    /** 还不知道：还没读过，或者正在读 */
    data object Unknown : BoundTelegram

    /** 没读到，reason 是给用户看的原因 */
    class Failed internal constructor(val reason: String) : BoundTelegram

    data object Unbound : BoundTelegram

    /** 绑了，name 是绑定的 Telegram 账号的名字，还没取到或者没取到时为 null */
    data class Bound internal constructor(val name: String?) : BoundTelegram
}

/** 账号与安全，照网页设置页的"安全""联系方式""双因素验证"三栏：最近登录的地址，改密码，绑定的邮箱和改邮箱，Telegram 提醒的绑定和解绑，两步验证开没开和开关 */
class AccountSecurity internal constructor(
    context: Context,
    webViews: WebViews,
    webData: WebData,
    pacer: RequestPacer,
    private val site: SiteClient,
    private val sessionStore: SessionStore,
    private val credentials: CredentialStore,
    scope: CoroutineScope,
) {
    private val twoFactorState = AccountState<TwoFactor>(sessionStore, scope) { TwoFactor.Unknown }
    private val newOtpState = AccountState<OtpSecret?>(sessionStore, scope) { null }
    private val twoFactorLoading = Mutex()
    private val emailState = AccountState<BoundEmail>(sessionStore, scope) { BoundEmail.Unknown }
    private val telegramState = AccountState<BoundTelegram>(sessionStore, scope) { BoundTelegram.Unknown }
    private val contactLoading = Mutex()
    private val telegramAuth = TelegramAuthorization(context, webViews, webData, pacer)

    /** 两步验证开没开，属于登录的账号，只放在内存里 */
    val twoFactor: StateFlow<TwoFactor> = twoFactorState.value

    /** 刚启用两步验证时站点给的密钥，站点只给这一次：留到用户说加进验证器了（[otpSaved]），中途离开页面再回来还在；只放在内存里 */
    val newOtp: StateFlow<OtpSecret?> = newOtpState.value

    /** 重新取两步验证开没开，进账号与安全页时调用；取的时候照常用已知的 */
    suspend fun refreshTwoFactor() = loadTwoFactor(always = true)

    /** 还不知道或者上次没取到时取一次，进两步验证页时调用 */
    suspend fun ensureTwoFactor() = loadTwoFactor(always = false)

    /** 绑定的邮箱，属于登录的账号，只放在内存里 */
    val email: StateFlow<BoundEmail> = emailState.value

    /** 绑没绑 Telegram 和绑定的账号，属于登录的账号，只放在内存里 */
    val telegram: StateFlow<BoundTelegram> = telegramState.value

    /** 绑定 Telegram 时要给用户看的 Telegram 授权页，没在绑定时为 null */
    val telegramAuthPage: StateFlow<WebView?> = telegramAuth.page

    /** 重新读绑定的邮箱和 Telegram，进账号与安全页时调用；读的时候照常用已知的 */
    suspend fun refreshContact() = loadContact(always = true)

    /** 邮箱还不知道或者上次没读到时读一次，进邮箱页、改密码页时调用 */
    suspend fun ensureEmail() = loadContact(always = false) { email.value is BoundEmail.Known }

    /** Telegram 还不知道或者上次没读到时读一次，进 Telegram 页时调用 */
    suspend fun ensureTelegram() = loadContact(always = false) { telegram.value.let { it is BoundTelegram.Unbound || it is BoundTelegram.Bound && it.name != null } }

    /**
     * 照网页绑定 Telegram：取机器人编号，在隐藏网页里弹出 Telegram 的授权页（[telegramAuthPage]），
     * 用户同意后把授权数据交给站点；绑上了返回 true，用户关掉授权页返回 false
     */
    suspend fun bindTelegram(): Boolean {
        sessionStore.requireUser(LOGIN_MESSAGE)
        val owner = sessionStore.identity
        val session = site.session
        val botId = site.read(NodeSeek.TELEGRAM_BOT_URL, on = session, parse = NodeSeek::parseTelegramBot)
        val auth = telegramAuth.run(botId, session.cookies) as? TelegramAuth.Granted ?: return false
        NodeSeek.checkTelegramBound(site.post(NodeSeek.telegramBindRequest(auth.data), on = session))
        telegramState.update(owner) { BoundTelegram.Bound(null) }
        loadTelegramName(owner)
        return true
    }

    /** 用户关掉了 Telegram 的授权页 */
    fun closeTelegramAuth() = telegramAuth.close()

    /** 解除绑定的 Telegram */
    suspend fun unbindTelegram() {
        sessionStore.requireUser(LOGIN_MESSAGE)
        val owner = sessionStore.identity
        NodeSeek.checkTelegramUnbound(site.post(NodeSeek.telegramUnbindRequest()))
        telegramState.update(owner) { BoundTelegram.Unbound }
    }

    /** 用账户密码启用两步验证，站点给的密钥放进 [newOtp] */
    suspend fun enableOtp(password: String) {
        sessionStore.requireUser(LOGIN_MESSAGE)
        val owner = sessionStore.identity
        NodeSeek.otpPasswordProblem(password)?.let { throw CheckFailed(it) }
        val secret = NodeSeek.parseOtpCreated(site.post(NodeSeek.otpRequest(enable = true, password = password)))
        newOtpState.update(owner) { secret }
        twoFactorState.update(owner) { TwoFactor.On }
    }

    /** 用户把 [newOtp] 加进验证器了，不再留着 */
    fun otpSaved() = newOtpState.update(sessionStore.identity) { null }

    /** 用账户密码关闭两步验证 */
    suspend fun disableOtp(password: String) {
        sessionStore.requireUser(LOGIN_MESSAGE)
        val owner = sessionStore.identity
        NodeSeek.otpPasswordProblem(password)?.let { throw CheckFailed(it) }
        NodeSeek.checkOtpRemoved(site.post(NodeSeek.otpRequest(enable = false, password = password)))
        newOtpState.update(owner) { null }
        twoFactorState.update(owner) { TwoFactor.Off }
    }

    /** 最近登录的地址和时间，每次看都从站点取 */
    suspend fun signInHistory(): List<SignInRecord> {
        sessionStore.requireUser(LOGIN_MESSAGE)
        return site.read(NodeSeek.SIGN_IN_HISTORY_URL, parse = NodeSeek::parseSignInHistory)
    }

    /** 把绑定的邮箱换成 email：code 是发到 email 的验证码，password 是账户密码，交之前由页面照网页检查（[NodeSeek.emailProblem]） */
    suspend fun changeEmail(email: String, code: String, password: String) {
        sessionStore.requireUser(LOGIN_MESSAGE)
        val owner = sessionStore.identity
        NodeSeek.checkEmailChanged(site.post(NodeSeek.emailRequest(email, code, password)))
        emailState.update(owner) { BoundEmail.Known(email) }
    }

    /** 让站点把验证码发到 email，先从 tokens 取一个人机验证令牌，令牌用过就作废 */
    suspend fun sendEmailCode(tokens: VerificationTokens, email: String, use: EmailCodeUse) {
        sessionStore.requireUser(LOGIN_MESSAGE)
        val token = tokens.take()
        NodeSeek.checkEmailCodeSent(site.post(NodeSeek.emailCodeRequest(email, use, token)))
    }

    /** 用原密码验证身份改密码，交之前由页面照网页检查（[NodeSeek.passwordProblem]）；改成了时，记住的密码换成新的 */
    suspend fun changePassword(oldPassword: String, password: String) {
        val uid = sessionStore.requireUser(LOGIN_MESSAGE).uid
        NodeSeek.checkPasswordChanged(site.post(NodeSeek.passwordRequest(oldPassword, password)))
        credentials.passwordChanged(uid, password)
    }

    /** 用发到绑定邮箱的验证码 code 验证身份改密码，交之前由页面照网页检查（[NodeSeek.passwordByEmailProblem]）；改成了时，记住的密码换成新的 */
    suspend fun changePasswordByEmail(code: String, password: String) {
        val uid = sessionStore.requireUser(LOGIN_MESSAGE).uid
        NodeSeek.checkPasswordChanged(site.post(NodeSeek.passwordByEmailRequest(code, password)))
        credentials.passwordChanged(uid, password)
    }

    /** 从网页设置页一次读出绑定的邮箱和绑没绑 Telegram，绑了再取绑定的账号；always 为 false 且 known 时不读；读不到时已知的照旧，还不知道的记成没读到 */
    private suspend fun loadContact(always: Boolean, known: () -> Boolean = { false }) = contactLoading.withLock {
        val owner = sessionStore.identity
        if (!always && known()) return@withLock
        emailState.update(owner) { if (it is BoundEmail.Failed) BoundEmail.Unknown else it }
        telegramState.update(owner) { if (it is BoundTelegram.Failed) BoundTelegram.Unknown else it }
        val contact = try {
            sessionStore.requireUser(LOGIN_MESSAGE)
            site.read(NodeSeek.SETTING_PAGE, parse = NodeSeek::parseContact)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Diagnostics.failed("读绑定的邮箱和 Telegram", e)
            emailState.update(owner) { if (it == BoundEmail.Unknown) BoundEmail.Failed(e.userMessage()) else it }
            telegramState.update(owner) { if (it == BoundTelegram.Unknown) BoundTelegram.Failed(e.userMessage()) else it }
            return@withLock
        }
        emailState.update(owner) { BoundEmail.Known(contact.email) }
        if (!contact.telegramBound) {
            telegramState.update(owner) { BoundTelegram.Unbound }
            return@withLock
        }
        telegramState.update(owner) { if (it is BoundTelegram.Bound) it else BoundTelegram.Bound(null) }
        loadTelegramName(owner)
    }

    /** 取绑定的 Telegram 账号的名字；没取到时照旧是"绑了"，名字留空 */
    private suspend fun loadTelegramName(owner: Identity) {
        val name = try {
            site.read(NodeSeek.TELEGRAM_ACCOUNT_URL, parse = NodeSeek::parseTelegramName)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Diagnostics.failed("取绑定的 Telegram 账号", e)
            return
        }
        telegramState.update(owner) { if (it is BoundTelegram.Bound) BoundTelegram.Bound(name) else it }
    }

    /** always 为 false 时已经知道开没开就不取；取不到时已知的照旧，还不知道时记成 [TwoFactor.Failed] */
    private suspend fun loadTwoFactor(always: Boolean) = twoFactorLoading.withLock {
        val owner = sessionStore.identity
        val known = twoFactor.value.let { it == TwoFactor.On || it == TwoFactor.Off }
        if (known && !always) return@withLock
        twoFactorState.update(owner) { if (it is TwoFactor.Failed) TwoFactor.Unknown else it }
        val next = try {
            sessionStore.requireUser(LOGIN_MESSAGE)
            if (site.read(NodeSeek.OTP_STATUS_URL, parse = NodeSeek::parseOtpEnabled)) TwoFactor.On else TwoFactor.Off
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Diagnostics.failed("取两步验证开没开", e)
            TwoFactor.Failed(e.userMessage())
        }
        twoFactorState.update(owner) { if (next is TwoFactor.Failed && it != TwoFactor.Unknown) it else next }
    }
}
