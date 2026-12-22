package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.EmailCodeUse
import com.coderzoe.seekx.core.MyAccount
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.OtpRefusal
import com.coderzoe.seekx.core.SignInReply
import com.coderzoe.seekx.core.SmsChallenge
import com.coderzoe.seekx.core.UnreadableReply
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** 站点接受了的账号密码，和登录成了以后要不要记住它 */
internal class SubmittedForm(val credentials: Credentials, val remember: Boolean)

/**
 * 一次登录，照站点的登录页由 app 直接发请求，都在这次登录自己的访问（session，Cookie 和令牌只在内存里）上：账号密码（带验证框的令牌）、两步验证、
 * 邮箱验证码登录、短信动态验证。登录类请求带上设备令牌，回复里给了新令牌就换上（见 [SiteClient.send]）。
 * 登录成了读出是哪个账号交给 finish，账号密码这一路走完的连同站点接受了的账号密码；没登录成时这次登录的东西都不留下
 */
class SignIn internal constructor(
    private val site: SiteClient,
    private val session: WebSession,
    private val tokens: VerificationTokens,
    private val scope: CoroutineScope,
    private val knownDevice: (username: String) -> Unit,
    private val finish: suspend (account: MyAccount, submitted: SubmittedForm?) -> Unit,
) {
    /** 站点接受了的账号密码，这次登录顺着它走完（两步验证、站点要求的邮箱验证）时一起交出去 */
    private var submitted: SubmittedForm? = null
    private var twoFactor: SignInReply.TwoFactor? = null
    private var emailRequired = false

    /** 短信动态验证要发的短信，换到短信这一步时用 [newSmsChallenge] 换一条 */
    var smsChallenge: SmsChallenge = NodeSeek.smsChallenge()
        private set

    /**
     * 账号密码登录：先取验证框的令牌（要用户点时由 [HumanVerification] 亮出来），remember 是登录成了以后要不要记住这个账号的密码。
     * 用户取消验证时抛出 [VerificationCancelled]，站点不让登录时抛出带它原话的 SiteRefusal
     */
    suspend fun password(username: String, password: String, remember: Boolean): SignInReply {
        val captcha = tokens.take()
        knownDevice(username)
        val reply = NodeSeek.parsePasswordSignIn(site.post(NodeSeek.passwordSignInRequest(username, password, captcha), on = session))
        submitted = SubmittedForm(Credentials(username, password), remember)
        return reached(reply)
    }

    /** 交两步验证码；没通过时抛出 [OtpRefusal]，这一次登录过期了的要从账号密码重来 */
    suspend fun otp(code: String): SignInReply {
        val pending = checkNotNull(twoFactor) { "没有等着交两步验证码的登录" }
        val reply = try {
            NodeSeek.parseOtpSignIn(site.post(NodeSeek.otpSignInRequest(code, pending), on = session))
        } catch (e: OtpRefusal) {
            if (e.expired) twoFactor = null
            throw e
        }
        return reached(reply)
    }

    /** 让站点把登录验证码发到 email，要验证框的令牌。用户取消验证时抛出 [VerificationCancelled]，站点没发出去时抛出带它原话的 SiteRefusal */
    suspend fun sendEmailCode(email: String) {
        NodeSeek.checkEmailCodeSent(site.post(NodeSeek.emailCodeRequest(email, EmailCodeUse.SignIn, tokens.take()), on = session))
    }

    /** 用发到 email 的验证码登录；站点拒绝时抛出带它原话的 SiteRefusal */
    suspend fun email(email: String, code: String) {
        NodeSeek.checkEmailSignedIn(site.post(NodeSeek.emailSignInRequest(email, code), on = session))
        signedIn(submitted.takeIf { emailRequired })
    }

    /** 用户回到账号密码、或者换一种方式登录：站点前面接受了的账号密码和给的两步验证都不再用，之后登录成了的可能是另一个账号 */
    fun startOver() {
        submitted = null
        twoFactor = null
        emailRequired = false
    }

    /** 换一条短信动态验证要发的短信 */
    fun newSmsChallenge(): SmsChallenge = NodeSeek.smsChallenge().also { smsChallenge = it }

    /**
     * 用户发完短信了：每隔 [SMS_CHECK_INTERVAL_MS] 问一次站点收到没有，最多问 [SMS_CHECK_TIMES] 次，收到了就用这个手机号登录。
     * countryCode 不带加号，两样都只有数字；一直没收到时抛出带网页说法的 SiteError，站点不让登录时抛出带它原话的 SiteRefusal
     */
    suspend fun checkSms(countryCode: String, number: String) {
        val phone = countryCode + number
        val challenge = smsChallenge
        val asking = NodeSeek.smsCheckAddress(phone, challenge)
        repeat(SMS_CHECK_TIMES) { time ->
            if (time > 0) delay(SMS_CHECK_INTERVAL_MS)
            if (site.read(asking, on = session, parse = NodeSeek::parseSmsReceived)) {
                NodeSeek.checkSmsSignedIn(site.post(NodeSeek.smsSignInRequest(phone, challenge), on = session))
                signedIn(null)
                return
            }
        }
        throw SiteError(NodeSeek.SMS_NOT_RECEIVED)
    }

    /** 不用了：关掉验证框和这次登录的访问 */
    fun destroy() {
        tokens.close()
        scope.launch { session.close() }
    }

    /** 站点让走到 reply 这一步，登录成了就读出是哪个账号 */
    private suspend fun reached(reply: SignInReply): SignInReply {
        twoFactor = reply as? SignInReply.TwoFactor
        emailRequired = reply is SignInReply.Email
        if (reply == SignInReply.Done) signedIn(submitted)
        return reply
    }

    private suspend fun signedIn(form: SubmittedForm?) {
        val account = site.read(NodeSeek.SETTING_PAGE, on = session) { NodeSeek.parsePageInfo(it)?.account } ?: throw UnreadableReply()
        finish(account, form)
    }
}
