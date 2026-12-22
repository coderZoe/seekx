package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.core.EmailCodeUse
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.PasswordProblem
import com.coderzoe.seekx.data.AccountSecurity
import com.coderzoe.seekx.data.BoundEmail
import com.coderzoe.seekx.data.VerificationTokens
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** 改密码时用什么验证身份：原密码，或者发到绑定邮箱的验证码 */
internal enum class PasswordProof(val label: String) {
    Password("密码验证"),
    Email("邮箱验证"),
}

/** 确定按钮上面写的原因：照网页先做的检查没过，或者站点不接受、网络出错 */
internal sealed interface PasswordError {
    data class Check(val problem: PasswordProblem) : PasswordError

    data class Failed(val reason: String) : PasswordError
}

/**
 * 改密码的表单，照网页设置页的"修改密码"：选一种验证身份的方式，填新密码两遍，交之前照网页检查；邮箱验证码发到绑定的邮箱。
 * 发验证码的结果写在验证码框下面，交不了的原因写在确定按钮上面，改成了弹提示
 */
@Stable
internal class PasswordForm(
    private val security: AccountSecurity,
    tokens: VerificationTokens,
    private val scope: CoroutineScope,
    actionScope: CoroutineScope,
    private val onToast: (Toast) -> Unit,
) {
    val oldPassword = TextFieldState()
    val password = TextFieldState()
    val again = TextFieldState()

    var proof by mutableStateOf(PasswordProof.Password)
        private set

    var error by mutableStateOf<PasswordError?>(null)
        private set

    /** 新密码不合要求：把要求那一行标红，不在按钮上面再写一遍 */
    val ruleBroken: Boolean get() = (error as? PasswordError.Check)?.problem == PasswordProblem.RuleBroken

    /** 写在确定按钮上面的原因 */
    val errorText: String?
        get() = when (val current = error) {
            is PasswordError.Check -> current.problem.message.takeIf { !ruleBroken }
            is PasswordError.Failed -> current.reason
            null -> null
        }

    /** 发到绑定邮箱的验证码 */
    val code = EmailCode(scope) { security.sendEmailCode(tokens, it, EmailCodeUse.Password) }

    val submitting = Work(actionScope, Throwable::userMessage) { error = PasswordError.Failed(it) }

    fun choose(proof: PasswordProof) {
        this.proof = proof
        error = null
        if (proof == PasswordProof.Email && security.email.value is BoundEmail.Failed) loadEmail()
    }

    /** 还不知道或者上次没读到绑定的邮箱时读一次 */
    fun loadEmail() {
        scope.launch { security.ensureEmail() }
    }

    fun sendCode() {
        val address = (security.email.value as? BoundEmail.Known)?.address ?: return
        error = null
        code.send(address)
    }

    fun submit() {
        val newPassword = password.text.toString()
        val problem = when (proof) {
            PasswordProof.Password -> NodeSeek.passwordProblem(oldPassword.text.toString(), newPassword, again.text.toString())
            PasswordProof.Email -> NodeSeek.passwordByEmailProblem(code.field.text.toString(), newPassword, again.text.toString())
        }
        error = problem?.let(PasswordError::Check)
        if (problem != null) return
        submitting.start {
            when (proof) {
                PasswordProof.Password -> security.changePassword(oldPassword.text.toString(), newPassword)
                PasswordProof.Email -> security.changePasswordByEmail(code.field.text.toString(), newPassword)
            }
            listOf(oldPassword, code.field, password, again).forEach { it.clearText() }
            onToast(Toast.done(NodeSeek.PASSWORD_CHANGED))
        }
    }
}
