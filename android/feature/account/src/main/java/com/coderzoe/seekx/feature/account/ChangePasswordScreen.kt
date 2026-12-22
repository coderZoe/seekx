package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.BoundEmail
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.ListLoading
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.PasswordField
import com.coderzoe.seekx.ui.Segmented
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.pageWidth
import kotlinx.coroutines.flow.StateFlow

/** 表单里输入框之间的距离 */
private val FIELD_GAP = 10.dp

/** 修改密码页，照网页设置页的"修改密码"：选密码验证或邮箱验证，新密码填两遍，交不了的原因写在确定上面 */
@Composable
fun ChangePasswordScreen(forum: Forum, onBack: () -> Unit) {
    val vm: ChangePasswordViewModel = viewModel { ChangePasswordViewModel(forum) }
    val form = vm.form
    val email by vm.email.collectAsStateWithLifecycle()
    val scroll = rememberScrollState()

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("修改密码") },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(vm.toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Column(
            Modifier.padding(padding).fillMaxSize().imePadding().verticalScroll(scroll).padding(horizontal = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            val width = Modifier.pageWidth()
            FormCaption("验证身份", width.padding(top = 12.dp))
            Segmented(PasswordProof.entries, form.proof, PasswordProof::label, form::choose, width)
            Spacer(Modifier.height(FIELD_GAP))
            when (form.proof) {
                PasswordProof.Password -> PasswordField(form.oldPassword, width, placeholder = "原密码")
                PasswordProof.Email -> EmailProof(form, email, width)
            }
            FormCaption("新密码", width.padding(top = 20.dp))
            PasswordField(form.password, width, placeholder = "新密码")
            Spacer(Modifier.height(FIELD_GAP))
            PasswordField(form.again, width, placeholder = "确认新密码")
            Text(
                NodeSeek.PASSWORD_HINT,
                style = MaterialTheme.typography.bodySmall,
                color = if (form.ruleBroken) MaterialTheme.colorScheme.destructive else MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = width.padding(start = 4.dp, top = 8.dp),
            )
            Column(width.padding(top = 16.dp, bottom = 24.dp)) {
                FormResult(form.errorText, done = null)
                Spacer(Modifier.height(8.dp))
                PrimaryButton("确定", form::submit, working = form.submitting.running)
            }
        }
    }
}

/** 用邮箱验证码验证身份：读绑定的邮箱时转圈，读不到写原因可以重试，没绑定时说明，有邮箱时是验证码框和发送按钮，下面写会发到哪、发码的结果 */
@Composable
private fun EmailProof(form: PasswordForm, email: BoundEmail, modifier: Modifier) {
    val scheme = MaterialTheme.colorScheme
    when (email) {
        BoundEmail.Unknown -> ListLoading(modifier)
        is BoundEmail.Failed -> ListNote(email.reason, modifier, action = "重试", onAction = form::loadEmail)
        is BoundEmail.Known -> {
            val address = email.address
            if (address == null) {
                Text("还没绑定邮箱，绑定后才能用邮箱验证", style = MaterialTheme.typography.bodyMedium, color = scheme.onSurfaceVariant, modifier = modifier.padding(4.dp))
            } else {
                EmailCodeField(form.code, form::sendCode, modifier, note = "验证码会发到 ${maskedEmail(address)}")
            }
        }
    }
}

/** 修改密码页的数据：表单和提示，进来就读绑定的邮箱，并打开一份人机验证令牌提前在后台验证，页面关掉时一起关掉 */
internal class ChangePasswordViewModel(forum: Forum) : ViewModel() {

    /** 绑定的邮箱，用邮箱验证时验证码发到这里 */
    val email: StateFlow<BoundEmail> = forum.accountSecurity.email

    private val tokens = forum.verification.openTokens()

    val toasts = ToastState()
    val form = PasswordForm(forum.accountSecurity, tokens, viewModelScope, forum.actionScope) { toasts.show(it) }

    init {
        form.loadEmail()
    }

    override fun onCleared() {
        tokens.close()
    }
}
