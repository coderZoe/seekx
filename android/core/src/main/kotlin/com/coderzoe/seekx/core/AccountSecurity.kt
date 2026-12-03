package com.coderzoe.seekx.core

import java.time.Instant
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.put

/** 发邮箱验证码的用途，和网页一样告诉站点这个码拿去做什么 */
enum class EmailCodeUse(internal val mode: String) {
    /** 改密码：验证码发到账号绑定的邮箱 */
    Password("password"),

    /** 改邮箱：验证码发到新邮箱 */
    Email("email"),

    /** 邮箱动态验证登录：验证码发到要登录的账号绑定的邮箱 */
    SignIn("totp"),
}

/** 改邮箱前照网页先做的检查没过的地方，message 是网页的原话 */
enum class EmailProblem(val message: String) {
    CodeEmpty("请输入验证码"),
    PasswordEmpty("密码不能为空"),
}

/** 改密码前照网页先做的检查没过的地方，message 是网页的原话，新密码不合要求时就是密码要求那一句 */
enum class PasswordProblem(val message: String) {
    OldPasswordEmpty("原密码不能为空"),
    CodeEmpty("请输入验证码"),
    RuleBroken(AccountSecurity.PASSWORD_HINT),
    Mismatch("密码不匹配"),
}

/** 网页设置页"联系方式"一栏的：绑定的邮箱（没绑时为 null），绑没绑 Telegram */
data class SettingContact(val email: String?, val telegramBound: Boolean)

/** 一次登录：从哪个 IP、什么时候，时间认不出时为 null */
data class SignInRecord(val ip: String, val time: Instant?)

/** 两步验证刚启用时站点给的：密钥，和放进验证器的 otpauth 链接，二维码里也是这个链接 */
data class OtpSecret(val secret: String, val uri: String)

/** 网页设置页的"安全""联系方式""双因素验证"三栏：最近登录的地址、改密码、改邮箱、两步验证，规则和检查和网页一致 */
internal object AccountSecurity {
    private const val PASSWORD_PATH = "/api/account/changePassword"
    private const val PASSWORD_BY_EMAIL_PATH = "/api/account/changePasswordByEmail"
    private const val EMAIL_CODE_PATH = "/api/email"
    private const val EMAIL_PATH = "/api/account/changeEmail"

    /** 网页对新密码的要求，规则和提示都是网页的 */
    private val PASSWORD_RULE = Regex("^[0-9a-zA-Z.\\-_]{6,18}$")
    const val PASSWORD_HINT = "密码长度范围在6-18个字符内，且仅允许 a-z A-Z 0-9 和 \"-_.\" 等字符."
    const val PASSWORD_CHANGED = "密码修改成功"
    private const val PASSWORD_FAILED = "密码修改失败"

    const val EMAIL_CHANGED = "邮箱修改成功"
    private const val EMAIL_INVALID = "邮箱不正确"

    /** 网页发验证码前检查邮箱用的规则，先转成小写再比 */
    private val EMAIL_RULE = Regex("""^(([^<>()\[\]\\.,;:\s@"]+(\.[^<>()\[\]\\.,;:\s@"]+)*)|(".+"))@((\[[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}])|(([a-zA-Z\-0-9]+\.)+[a-zA-Z]{2,}))$""")

    /** 验证码发出去之后网页的提示，和网页一样过 60 秒才能再发 */
    const val EMAIL_CODE_SENT = "验证码已经发送，如未收到请检查垃圾邮件"
    private const val EMAIL_CODE_FAILED = "操作失败"
    const val EMAIL_CODE_INTERVAL_SECONDS = 60

    private const val OTP_PATH = "/api/account/otp"
    val OTP_STATUS_URL = siteApi("/api/account/otp-status")
    private const val OTP_CREATE = "create"
    private const val OTP_REMOVE = "remove"
    private const val OTP_STATUS_FAILED = "获取otp状态失败"
    private const val OTP_CREATE_FAILED = "创建otp失败"
    private const val OTP_REMOVE_FAILED = "关闭otp失败"
    private const val OTP_PASSWORD_EMPTY = "请输入账户密码"

    val SIGN_IN_HISTORY_URL = siteApi("/api/account/signIn-history")
    private const val SIGN_IN_HISTORY_FAILED = "获取登录历史失败"

    /** Cloudflare 人机验证给的令牌，网页发验证码时说明它来自 Turnstile 第 3 版 */
    private const val CAPTCHA_SOURCE = "turnstile"
    private const val CAPTCHA_VERSION = "v3"

    /** 设置页内嵌的登录信息里的联系方式 */
    fun contact(config: JsonObject): SettingContact =
        SettingContact((config["user"] as? JsonObject)?.str("email")?.takeIf { it.isNotBlank() }, TelegramLink.bound(config))

    /** 用原密码改之前照网页检查，没问题时为 null */
    fun passwordProblem(oldPassword: String, password: String, again: String): PasswordProblem? =
        if (oldPassword.isBlank()) PasswordProblem.OldPasswordEmpty else newPasswordProblem(password, again)

    /** 用邮箱验证码改之前照网页检查，没问题时为 null */
    fun passwordByEmailProblem(code: String, password: String, again: String): PasswordProblem? =
        if (code.isEmpty()) PasswordProblem.CodeEmpty else newPasswordProblem(password, again)

    fun passwordRequest(oldPassword: String, password: String) = SiteRequest(
        PASSWORD_PATH,
        Requests.json {
            put("oldPassword", oldPassword)
            put("password", password)
        },
        tokens = TokenUse.Renew,
    )

    fun passwordByEmailRequest(code: String, password: String) = SiteRequest(
        PASSWORD_BY_EMAIL_PATH,
        Requests.json {
            put("password", password)
            put("captcha", code)
        },
        tokens = TokenUse.Renew,
    )

    fun passwordChanged(text: String) {
        Responses.accepted(text, PASSWORD_FAILED)
    }

    /** 让站点把验证码发到 email。token 是这一次 Cloudflare 人机验证给的，用一次就作废 */
    fun emailCodeRequest(email: String, use: EmailCodeUse, token: String) = SiteRequest(
        EMAIL_CODE_PATH,
        Requests.json {
            put("email", email)
            put("mode", use.mode)
            put("token", token)
            put("source", CAPTCHA_SOURCE)
            put("version", CAPTCHA_VERSION)
        },
    )

    fun emailCodeSent(text: String) {
        Responses.accepted(text, EMAIL_CODE_FAILED)
    }

    /** 发验证码到 email 之前照网页检查它像不像邮箱，没问题时为 null */
    fun emailAddressProblem(email: String): String? = if (EMAIL_RULE.matches(email.lowercase())) null else EMAIL_INVALID

    /** 改邮箱之前照网页检查，先看验证码再看密码，没问题时为 null */
    fun emailProblem(code: String, password: String): EmailProblem? = when {
        code.isEmpty() -> EmailProblem.CodeEmpty
        password.isBlank() -> EmailProblem.PasswordEmpty
        else -> null
    }

    /** 把绑定的邮箱换成 email：code 是发到 email 的验证码，password 是账户密码 */
    fun emailRequest(email: String, code: String, password: String) = SiteRequest(
        EMAIL_PATH,
        Requests.json {
            put("email", email)
            put("password", password)
            put("captcha", code)
        },
    )

    fun emailChanged(text: String) {
        Responses.accepted(text)
    }

    /** 最近登录的地址和时间，照站点给的先后 */
    fun signInHistory(text: String): List<SignInRecord> {
        val list = Responses.accepted(text, SIGN_IN_HISTORY_FAILED)["historyIp"] as? JsonArray ?: throw UnreadableReply()
        return list.mapNotNull { item -> (item as? JsonObject)?.let { json -> json.str("ip")?.let { SignInRecord(it, json.time("time")) } } }
    }

    /** 两步验证开没开 */
    fun otpEnabled(text: String): Boolean = Responses.accepted(text, OTP_STATUS_FAILED).bool("enabled") == true

    /** 启用、关闭两步验证之前照网页检查账户密码，没问题时为 null */
    fun otpPasswordProblem(password: String): String? = if (password.isEmpty()) OTP_PASSWORD_EMPTY else null

    /** 启用两步验证（enable 为 true）或关闭，都要账户密码 */
    fun otpRequest(enable: Boolean, password: String) = SiteRequest(
        OTP_PATH,
        Requests.json {
            put("action", if (enable) OTP_CREATE else OTP_REMOVE)
            put("password", password)
        },
    )

    fun otpCreated(text: String): OtpSecret {
        val json = Responses.accepted(text, OTP_CREATE_FAILED)
        val secret = json.str("secret") ?: throw UnreadableReply()
        val uri = json.str("uri") ?: throw UnreadableReply()
        return OtpSecret(secret, uri)
    }

    fun otpRemoved(text: String) {
        Responses.accepted(text, OTP_REMOVE_FAILED)
    }

    private fun newPasswordProblem(password: String, again: String): PasswordProblem? = when {
        !PASSWORD_RULE.matches(password) -> PasswordProblem.RuleBroken
        password != again -> PasswordProblem.Mismatch
        else -> null
    }
}
