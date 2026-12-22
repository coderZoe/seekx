package com.coderzoe.seekx.core

import java.net.URI
import kotlin.random.Random
import kotlinx.serialization.json.put

/** 短信动态验证要发的短信：用要登录的手机号把 [content] 发到 [receiver] */
class SmsChallenge internal constructor(internal val code: String) {
    val content: String = SignIn.SMS_PREFIX + code

    /** 收短信的号码的国家码，不带加号 */
    val receiverCountryCode: String = SignIn.SMS_RECEIVER_COUNTRY_CODE

    val receiverNumber: String = SignIn.SMS_RECEIVER_NUMBER

    /** 照网页写成"+1 6027538623" */
    val receiver: String = "+$receiverCountryCode $receiverNumber"
}

/** 账号密码或两步验证之后站点让走的下一步 */
sealed interface SignInReply {
    /** 登录成了 */
    data object Done : SignInReply

    /** 账号开了两步验证，带着这一次的 session 交验证器里的数字 */
    class TwoFactor internal constructor(internal val session: String) : SignInReply

    /** 站点要求这次登录验证邮箱，email 是站点带过来的邮箱，没带时为 null */
    data class Email(val email: String?) : SignInReply
}

/** 两步验证码没通过，message 是站点的原话：expired 为 true 是这次登录过期了，要从账号密码重来；emailFallback 是站点给的改用邮箱登录的入口，没给时为 null */
class OtpRefusal internal constructor(message: String, val expired: Boolean, val emailFallback: SignInReply.Email?) : SiteRefusal(message)

/** 登录：站点的登录页和注册页、读登录信息的页面脚本、账号密码和两步验证、邮箱验证码登录、短信动态验证、退出登录 */
internal object SignIn {
    const val LOGIN_URL = NodeSeek.BASE_URL + "/signIn.html"
    const val REGISTER_URL = NodeSeek.BASE_URL + "/register.html"
    const val ACCOUNT_SCRIPT = "window.__config__ ? window.__config__.user : null"

    private const val SIGN_IN_PATH = "/api/account/signIn"
    private const val EMAIL_SIGN_IN_PATH = "/api/account/emailSignIn"

    /** 站点要求验证邮箱时让跳去的邮箱登录页，email 带着邮箱 */
    private const val EMAIL_SIGN_IN_PAGE = "/emailSignIn.html"
    private const val EMAIL_PARAM = "email="

    /** 账号密码登录带的验证框令牌，和说是哪家的验证框 */
    private const val CAPTCHA_TOKEN_HEADER = "x-captcha-token"
    private const val CAPTCHA_SOURCE_HEADER = "x-captcha-source"
    private const val CAPTCHA_SOURCE = "turnstile"

    /** 两步验证这一次登录过期了 */
    private const val OTP_EXPIRED = "OTP_EXPIRED_OR_NOT_EXIST"
    private const val FAILED = "操作失败"

    /** 短信动态验证，照网页的短信登录页：随机生成 4 位数字，让用户用要登录的手机号把"nodeseek"加这 4 位发到站点的美国号码 */
    private const val SMS_CODE_DIGITS = 4
    const val SMS_PREFIX = "nodeseek"
    const val SMS_RECEIVER_COUNTRY_CODE = "1"
    const val SMS_RECEIVER_NUMBER = "6027538623"
    private const val SMS_CHECK_PATH = "/api/sms-challenge/phone/"
    private const val SMS_SIGN_IN_PATH = "/api/account/smsSignIn"
    private const val CREDENTIALS_MISSING = "用户名及密码不能为空"
    private const val PHONE_MISSING = "请输入手机号"
    private const val COUNTRY_CODE_MISSING = "请输入国家码"

    /** 站点一直没收到这条短信时网页的说法 */
    const val SMS_NOT_RECEIVED = "验证失败"

    fun signOutRequest() = SiteRequest(
        path = "/api/account/signOut",
        body = null,
        headers = mapOf(Requests.CHALLENGE_HEADER to Requests.CHALLENGE_TOKEN),
    )

    /** 账号密码登录，captcha 是验证框给的令牌 */
    fun passwordRequest(username: String, password: String, captcha: String) = SiteRequest(
        SIGN_IN_PATH,
        Requests.json {
            put("username", username)
            put("password", password)
        },
        headers = mapOf(CAPTCHA_TOKEN_HEADER to captcha, CAPTCHA_SOURCE_HEADER to CAPTCHA_SOURCE),
        tokens = TokenUse.SignIn,
    )

    /** 交两步验证码 */
    fun otpRequest(code: String, twoFactor: SignInReply.TwoFactor) = SiteRequest(
        SIGN_IN_PATH,
        Requests.json {
            put("otp_code", code)
            put("otp_session", twoFactor.session)
        },
        tokens = TokenUse.SignIn,
    )

    /** 用发到邮箱的验证码登录 */
    fun emailRequest(email: String, code: String) = SiteRequest(
        EMAIL_SIGN_IN_PATH,
        Requests.json {
            put("email", email)
            put("code", code)
        },
        tokens = TokenUse.SignIn,
    )

    /** 账号密码登录的回复：要两步验证、要验证邮箱，或者登录成了；没登录成时抛出带站点原话的 [SiteRefusal] */
    fun passwordReply(text: String): SignInReply {
        val json = Responses.accepted(text)
        if (json.bool("need2FA") == true) return SignInReply.TwoFactor(json.str("otpSession") ?: throw UnreadableReply())
        return redirected(json.str("redirect"))
    }

    /** 两步验证的回复：要验证邮箱，或者登录成了；没通过时抛出 [OtpRefusal] */
    fun otpReply(text: String): SignInReply {
        val json = parseJsonObject(text) ?: throw UnreadableReply()
        if (json.bool("success") == true) return redirected(json.str("redirect"))
        throw OtpRefusal(json.str("message") ?: FAILED, json.str("error") == OTP_EXPIRED, json.str("redirectEmail")?.let(::emailPage))
    }

    fun emailSignedIn(text: String) {
        Responses.accepted(text)
    }

    /** 登录请求成了以后站点让跳去的地方：跳去邮箱登录页是要验证邮箱，别的都是登录成了 */
    private fun redirected(redirect: String?): SignInReply = redirect?.let(::emailPage) ?: SignInReply.Done

    /** url 是站点的邮箱登录页时读出带着的邮箱，不是时为 null */
    private fun emailPage(url: String): SignInReply.Email? {
        val uri = runCatching { URI("${NodeSeek.BASE_URL}/").resolve(url) }.getOrNull() ?: return null
        if (uri.host != NodeSeek.HOST || uri.path != EMAIL_SIGN_IN_PAGE) return null
        val email = uri.rawQuery?.split('&')?.firstOrNull { it.startsWith(EMAIL_PARAM) }?.removePrefix(EMAIL_PARAM)
        return SignInReply.Email(email?.let(::decodeForm)?.takeIf { it.isNotEmpty() })
    }

    fun smsChallenge(random: Random = Random.Default) = SmsChallenge((1..SMS_CODE_DIGITS).joinToString("") { random.nextInt(10).toString() })

    /** 交给站点前检查用户名和密码填没填，提示照网页；没问题时为 null */
    fun credentialsProblem(username: String, password: String): String? = CREDENTIALS_MISSING.takeIf { username.isBlank() || password.isEmpty() }

    /** 核对前检查手机号，网页只查号码有没有填，国家码是 app 另外查的；没问题时为 null */
    fun smsPhoneProblem(countryCode: String, number: String): String? = when {
        number.isEmpty() -> PHONE_MISSING
        countryCode.isEmpty() -> COUNTRY_CODE_MISSING
        else -> null
    }

    /** 问站点有没有收到 phone 发来的这条短信，phone 照网页是国家码直接接着号码 */
    fun smsCheckAddress(phone: String, challenge: SmsChallenge) = siteApi("$SMS_CHECK_PATH$phone?code=${challenge.code}")

    /** 站点收到了这条短信 */
    fun smsReceived(text: String): Boolean = (parseJsonObject(text) ?: throw UnreadableReply()).bool("success") == true

    /** 站点收到短信以后用这个手机号登录 */
    fun smsSignInRequest(phone: String, challenge: SmsChallenge) = SiteRequest(
        SMS_SIGN_IN_PATH,
        Requests.json {
            put("phone", phone)
            put("code", challenge.code)
        },
    )

    fun smsSignedIn(text: String) {
        Responses.accepted(text)
    }
}
