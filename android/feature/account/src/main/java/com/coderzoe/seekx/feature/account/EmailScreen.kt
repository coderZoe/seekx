package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.EmailCodeUse
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.AccountSecurity
import com.coderzoe.seekx.data.BoundEmail
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.VerificationTokens
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.FormField
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.ListLoading
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.PasswordField
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.pageWidth
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** 表单里输入框之间的距离 */
private val FIELD_GAP = 10.dp

/** 邮箱页，照网页设置页"联系方式"的改邮箱：上面写打了码的现在绑定的邮箱，下面填新邮箱、发到新邮箱的验证码和账户密码，交不了的原因写在确定上面 */
@Composable
fun EmailScreen(forum: Forum, onBack: () -> Unit) {
    val vm: EmailViewModel = viewModel { EmailViewModel(forum) }
    val email by vm.email.collectAsStateWithLifecycle()
    val form = vm.form
    val scroll = rememberScrollState()

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("邮箱") },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(vm.toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Column(Modifier.padding(padding).fillMaxSize().imePadding().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
            val width = Modifier.pageWidth().padding(horizontal = 16.dp)
            when (val bound = email) {
                BoundEmail.Unknown -> ListLoading(width.padding(top = 24.dp))
                is BoundEmail.Failed -> ListNote(bound.reason, width.padding(top = 24.dp), action = "重试", onAction = vm::loadEmail)
                is BoundEmail.Known -> {
                    bound.address?.let { address -> GroupCard(Modifier.padding(top = 12.dp)) { ValueRow("当前邮箱", maskedEmail(address)) } }
                    FormCaption(if (bound.address != null) "修改邮箱" else "添加邮箱", width.padding(top = 20.dp))
                    FormField(form.newEmail, width, placeholder = "新邮箱", keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email))
                    Spacer(Modifier.height(FIELD_GAP))
                    EmailCodeField(form.code, form::sendCode, width)
                    FormCaption("为确保是用户本人，请输入密码", width.padding(top = 20.dp))
                    PasswordField(form.password, width, placeholder = "密码")
                    Column(width.padding(top = 16.dp, bottom = 24.dp)) {
                        FormResult(form.errorText, done = null)
                        Spacer(Modifier.height(8.dp))
                        PrimaryButton("确定", form::submit, working = form.submitting.running)
                    }
                }
            }
        }
    }
}

/**
 * 改邮箱的表单，照网页：交之前先看验证码再看密码，没过的原因是网页的原话。
 * 发验证码的结果写在验证码框下面，交不了的原因写在确定按钮上面，改成了弹提示
 */
@Stable
internal class EmailForm(
    private val security: AccountSecurity,
    tokens: VerificationTokens,
    scope: CoroutineScope,
    actionScope: CoroutineScope,
    private val onToast: (Toast) -> Unit,
) {
    val newEmail = TextFieldState()
    val password = TextFieldState()

    /** 写在确定按钮上面的原因 */
    var errorText by mutableStateOf<String?>(null)
        private set

    /** 发到新邮箱的验证码 */
    val code = EmailCode(scope) { security.sendEmailCode(tokens, it, EmailCodeUse.Email) }

    val submitting = Work(actionScope, Throwable::userMessage) { errorText = it }

    fun sendCode() {
        errorText = null
        code.send(newEmail.text.toString())
    }

    fun submit() {
        val problem = NodeSeek.emailProblem(code.field.text.toString(), password.text.toString())
        errorText = problem?.message
        if (problem != null) return
        submitting.start {
            security.changeEmail(newEmail.text.toString(), code.field.text.toString(), password.text.toString())
            listOf(newEmail, code.field, password).forEach { it.clearText() }
            onToast(Toast.done(NodeSeek.EMAIL_CHANGED))
        }
    }
}

/** 邮箱页的数据：表单和提示，进来就读绑定的邮箱，并打开一份人机验证令牌提前在后台验证，页面关掉时一起关掉 */
internal class EmailViewModel(forum: Forum) : ViewModel() {
    private val security = forum.accountSecurity
    private val tokens = forum.verification.openTokens()

    val toasts = ToastState()
    val email: StateFlow<BoundEmail> = security.email
    val form = EmailForm(security, tokens, viewModelScope, forum.actionScope) { toasts.show(it) }

    init {
        loadEmail()
    }

    /** 还不知道或者上次没读到时读一次 */
    fun loadEmail() {
        viewModelScope.launch { security.ensureEmail() }
    }

    override fun onCleared() {
        tokens.close()
    }
}
