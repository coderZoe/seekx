package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.OtpRefusal
import com.coderzoe.seekx.core.SignInReply
import com.coderzoe.seekx.core.SmsChallenge
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.WebSignIn
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.ToastState
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/** 登录页露出来的是哪一步 */
internal sealed interface LoginStep {
    /** 账号密码 */
    data object Password : LoginStep

    /** 账号开了两步验证，填验证器里的 6 位数字 */
    data object TwoFactor : LoginStep

    /** 填邮箱验证码登录：fixedEmail 是站点带过来的邮箱，自己选邮箱动态验证时为 null、邮箱由用户填；required 为 true 是站点要求这次登录验证邮箱，false 是用户自己改用邮箱 */
    data class Email(val fixedEmail: String?, val required: Boolean) : LoginStep

    /** 短信动态验证：用要登录的手机号把 challenge 发出去 */
    data class Sms(val challenge: SmsChallenge) : LoginStep
}

/** 两步验证码几位 */
internal const val OTP_LENGTH = 6

/** 短信动态验证默认的国家码 */
private const val DEFAULT_COUNTRY_CODE = "86"

/**
 * 登录页的状态，随页面关闭一起销毁：一次登录（[SignIn]），按站点的回复在账号密码、两步验证、邮箱验证码、短信动态验证之间换，
 * 人机验证由 app 统一的验证浮层露出来。账号密码只放在内存里，登录成功且勾选记住时才加密保存；uid 是要重新登录的账号，填好它记住的账号密码
 */
internal class LoginViewModel(private val forum: Forum, private val uid: Long?) : ViewModel() {
    val username = TextFieldState()
    val password = TextFieldState()
    val otp = TextFieldState()
    val email = TextFieldState()
    val countryCode = TextFieldState(DEFAULT_COUNTRY_CODE)
    val phone = TextFieldState()
    val toasts = ToastState()

    var rememberPassword by mutableStateOf(true)
    var hasSaved by mutableStateOf(false)
        private set
    var step by mutableStateOf<LoginStep>(LoginStep.Password)
        private set

    /** 交给站点了、在等它回话 */
    var busy by mutableStateOf(false)
        private set
    var error by mutableStateOf<String?>(null)
        private set

    /** 两步验证码没通过时站点给的改用邮箱登录的入口，没给时为 null */
    var emailFallback by mutableStateOf<SignInReply.Email?>(null)
        private set

    /** 打开着的站点网页：在网页中登录或注册，没打开时为 null */
    var web by mutableStateOf<WebSignIn?>(null)
    var finished by mutableStateOf(false)
        private set

    private val signIn = forum.login.openSignIn(uid) { finished = true }

    /** 邮箱登录的验证码：发到邮箱，过 60 秒才能再发，结果写在验证码框下面 */
    val emailCode = EmailCode(viewModelScope) { signIn.sendEmailCode(it) }


    /** 交给站点、还在等它回话的那一步 */
    private var talking: Job? = null

    init {
        if (uid != null) viewModelScope.launch {
            forum.login.savedCredentials(uid)?.let {
                username.setTextAndPlaceCursorAtEnd(it.username)
                password.setTextAndPlaceCursorAtEnd(it.password)
                hasSaved = true
            }
        }
    }

    fun signIn() {
        if (busy) return
        error = NodeSeek.credentialsProblem(username.text.toString(), password.text.toString())
        if (error != null) return
        talk { reach(signIn.password(username.text.toString(), password.text.toString(), rememberPassword)) }
    }

    /** 交两步验证码；站点说这次登录过期了时回到账号密码，给了改用邮箱的入口时记下 */
    fun submitOtp() {
        if (busy || otp.text.length < OTP_LENGTH) return
        talk {
            try {
                reach(signIn.otp(otp.text.toString()))
            } catch (e: OtpRefusal) {
                e.emailFallback?.let { emailFallback = it }
                if (e.expired) {
                    step = LoginStep.Password
                    otp.clearText()
                }
                throw e
            }
        }
    }

    /** 两步验证填不出来，照站点给的入口改用邮箱登录 */
    fun useEmailInstead() {
        val fallback = emailFallback ?: return
        turn(LoginStep.Email(fallback.email, required = false))
    }

    fun openEmail() = turn(LoginStep.Email(fixedEmail = null, required = false))

    /** 换到短信动态验证：换一条要发的短信 */
    fun openSms() = turn(LoginStep.Sms(signIn.newSmsChallenge()))

    /** 从别的步骤回到账号密码；已经在账号密码时返回 false，由页面自己关掉 */
    fun back(): Boolean {
        if (step == LoginStep.Password) return false
        turn(LoginStep.Password)
        otp.clearText()
        return true
    }

    fun sendEmailCode() {
        error = null
        emailCode.send(emailAddress())
    }

    fun submitEmailCode() {
        if (busy) return
        talk { signIn.email(emailAddress(), emailCode.field.text.toString().trim()) }
    }

    /** 用户发完短信了，问站点收到没有 */
    fun checkSms() {
        if (busy) return
        val countryCode = countryCode.text.filter(Char::isDigit).toString()
        val number = phone.text.filter(Char::isDigit).toString()
        error = NodeSeek.smsPhoneProblem(countryCode, number)
        if (error == null) talk { signIn.checkSms(countryCode, number) }
    }

    fun forgetSaved() {
        val uid = uid ?: return
        viewModelScope.launch {
            forum.login.forgetCredentials(uid)
            username.clearText()
            password.clearText()
            hasSaved = false
        }
    }

    /** 在网页中登录或注册成功了 */
    fun finish() {
        finished = true
    }

    override fun onCleared() = signIn.destroy()

    /** 邮箱登录用的邮箱：站点带过来的，或者用户填的 */
    private fun emailAddress(): String = (step as? LoginStep.Email)?.fixedEmail ?: email.text.toString().trim()

    /** 站点让走到的下一步；登录成了时页面随即关掉 */
    private fun reach(reply: SignInReply) {
        when (reply) {
            SignInReply.Done -> Unit
            is SignInReply.TwoFactor -> {
                emailFallback = null
                arrive(LoginStep.TwoFactor)
            }
            is SignInReply.Email -> arrive(LoginStep.Email(reply.email, required = true))
        }
    }

    /** 用户自己换到 next 这一步：还在等站点回话的那一步不要了，前面填的验证码也清掉 */
    private fun turn(next: LoginStep) {
        talking?.cancel()
        signIn.startOver()
        emailCode.clear()
        arrive(next)
    }

    private fun arrive(next: LoginStep) {
        step = next
        error = null
        busy = false
    }

    /** 把这一步交给站点，等它回话，出错时显示原因；用户自己换到别的步骤后（[turn]）它的回话和错误都不算数 */
    private fun talk(action: suspend () -> Unit) {
        error = null
        busy = true
        talking = viewModelScope.launch {
            try {
                action()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                busy = false
                error = e.userMessage()
            }
        }
    }
}
