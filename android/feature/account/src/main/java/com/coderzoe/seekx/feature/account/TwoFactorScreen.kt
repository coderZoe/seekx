package com.coderzoe.seekx.feature.account

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.OtpSecret
import com.coderzoe.seekx.data.AccountSecurity
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.TwoFactor
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.GROUP_CARD_MARGIN
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.ListLoading
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.PasswordField
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.QrCode
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.accentTile
import com.coderzoe.seekx.ui.destructiveButton
import com.coderzoe.seekx.ui.greenAccent
import com.coderzoe.seekx.ui.greyAccent
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.openOrToast
import com.coderzoe.seekx.ui.pageWidth
import com.coderzoe.seekx.ui.rememberCopyText
import com.coderzoe.seekx.ui.softButton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

private val QR_SIZE = 200.dp
private val STEP_NUMBER_SIZE = 22.dp
private val PILL_SHAPE = RoundedCornerShape(6.dp)

/** 藏着的密钥显示成这样，和网页一样不露长度 */
private const val HIDDEN_SECRET = "*****"

/** 两步验证页，照网页设置页的"双因素验证"：输账户密码启用或关闭，刚启用时显示加进验证器的两步 */
@Composable
fun TwoFactorScreen(forum: Forum, onBack: () -> Unit) {
    val vm: TwoFactorViewModel = viewModel { TwoFactorViewModel(forum.accountSecurity, forum.actionScope) }
    val twoFactor by vm.twoFactor.collectAsStateWithLifecycle()
    val scroll = rememberScrollState()
    var confirmingOff by remember { mutableStateOf(false) }

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("两步验证") },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(vm.toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Column(
            Modifier.padding(padding).fillMaxSize().imePadding().verticalScroll(scroll),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            val width = Modifier.pageWidth()
            val form = width.padding(horizontal = GROUP_CARD_MARGIN).padding(top = 20.dp, bottom = 24.dp)
            when (val state = twoFactor) {
                TwoFactor.Unknown -> ListLoading(width.padding(top = 24.dp))
                is TwoFactor.Failed -> ListNote(state.reason, width.padding(top = 24.dp), action = "重试", onAction = vm::load)
                TwoFactor.Off -> {
                    Lead(enabled = false, Modifier.padding(top = 12.dp))
                    PasswordStep(vm.password, vm.error, form) {
                        PrimaryButton("启用两步验证", vm::enable, working = vm.working.running)
                    }
                }
                TwoFactor.On -> {
                    Lead(enabled = true, Modifier.padding(top = 12.dp))
                    val secret = vm.secret
                    if (secret != null) {
                        Setup(secret, width.padding(top = 16.dp), vm.toasts::show)
                        PrimaryButton("我已加进验证器", vm::finishSetup, form)
                    } else {
                        PasswordStep(vm.password, vm.error, form) {
                            CapsuleButton(
                                "关闭两步验证",
                                onClick = { confirmingOff = true },
                                modifier = Modifier.fillMaxWidth(),
                                size = ButtonSize.Large,
                                look = MaterialTheme.colorScheme.destructiveButton,
                                enabled = vm.password.text.isNotEmpty(),
                                busy = vm.working.running,
                            )
                        }
                    }
                }
            }
        }
    }

    if (confirmingOff) {
        Alert(
            onDismiss = { confirmingOff = false },
            title = "确定关闭两步验证？",
            message = "关闭后账户安全性会降低",
            actions = listOf(DialogAction("取消") {}, DialogAction("关闭", destructive = true, onClick = vm::disable)),
        )
    }
}

/** 输账户密码的一组：密码框、交不了的原因、下面的按钮 */
@Composable
private fun PasswordStep(password: TextFieldState, error: String?, modifier: Modifier, button: @Composable () -> Unit) {
    Column(modifier) {
        PasswordField(password, placeholder = "账户密码")
        Spacer(Modifier.height(8.dp))
        AnimatedVisibility(error != null) { ErrorText(error.orEmpty()) }
        Spacer(Modifier.height(8.dp))
        button()
    }
}

/** 最上面一张卡：标题、开没开、一句说明（照网页原话缩短成一行） */
@Composable
private fun Lead(enabled: Boolean, modifier: Modifier) {
    val scheme = MaterialTheme.colorScheme
    GroupCard(modifier) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("两步验证", style = MaterialTheme.typography.titleMedium)
                val accent = if (enabled) scheme.greenAccent else scheme.greyAccent
                Text(
                    if (enabled) "已启用" else "未启用",
                    style = MaterialTheme.typography.labelMedium,
                    color = accent,
                    modifier = Modifier.background(scheme.accentTile(accent), PILL_SHAPE).padding(horizontal = 8.dp, vertical = 2.dp),
                )
            }
            Text(
                "开启后，登录时会强制验证动态密码",
                style = MaterialTheme.typography.bodyMedium,
                color = scheme.onSurfaceVariant,
            )
        }
    }
}

/** 加进验证器的两步：扫二维码（装了验证器时多一个直接加进去的按钮）、备份密钥（先藏着，能显示、复制），最后是网页那句提醒 */
@Composable
private fun Setup(secret: OtpSecret, modifier: Modifier, onToast: (Toast) -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val context = LocalContext.current
    val hasAuthenticator = remember(secret.uri) { hasAuthenticator(context, secret.uri) }
    val copy = rememberCopyText(onToast)
    var shown by rememberSaveable { mutableStateOf(false) }
    Column(modifier) {
        GroupCard {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                Step(1, "扫描二维码", "使用 Google Authenticator, 1Password, Authy 等应用扫描.") {
                    QrCode(secret.uri, QR_SIZE)
                    if (hasAuthenticator) {
                        CapsuleButton("在本机验证器里打开", { context.openOrToast(secret.uri, onToast) }, Modifier.padding(top = 12.dp), look = scheme.softButton)
                    }
                }
                Step(2, "备份密钥（可选）", "你可以备份这个密钥，它的作用和上图的二维码相同") {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            if (shown) secret.secret else HIDDEN_SECRET,
                            style = MaterialTheme.typography.bodyMedium.copy(fontFamily = FontFamily.Monospace),
                            modifier = Modifier.weight(1f, fill = false),
                        )
                        PlainTextButton(if (shown) "隐藏" else "显示", { shown = !shown })
                        PlainTextButton("复制", { copy("两步验证密钥", secret.secret) })
                    }
                }
            }
        }
        Text(
            "下次登录时，需要提供使用你的验证器软件中的动态密码进一步验证",
            style = MaterialTheme.typography.bodySmall,
            color = scheme.onSurfaceVariant,
            modifier = Modifier.padding(start = GROUP_CARD_MARGIN + 4.dp, end = GROUP_CARD_MARGIN, top = 8.dp),
        )
    }
}

/** 一步：左边圆圈里的序号，右边标题、说明和这一步的内容 */
@Composable
private fun Step(number: Int, title: String, description: String, content: @Composable () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.size(STEP_NUMBER_SIZE).background(scheme.primary, CircleShape), contentAlignment = Alignment.Center) {
            Text("$number", style = MaterialTheme.typography.labelMedium, color = scheme.onPrimary)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(title, style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold))
            Text(description, style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant)
            Spacer(Modifier.height(4.dp))
            content()
        }
    }
}

/** 手机上有没有能打开 otpauth 链接的验证器 */
private fun hasAuthenticator(context: Context, uri: String): Boolean =
    Intent(Intent.ACTION_VIEW, Uri.parse(uri)).resolveActivity(context.packageManager) != null

/** 两步验证页的数据：开没开、刚启用时站点给的密钥、输的账户密码、交不了的原因 */
internal class TwoFactorViewModel(private val security: AccountSecurity, actionScope: CoroutineScope) : ViewModel() {
    val twoFactor: StateFlow<TwoFactor> = security.twoFactor

    /** 刚启用时站点这一次给的密钥，显示加进验证器的两步时不为 null */
    var secret by mutableStateOf<OtpSecret?>(null)
        private set

    var error by mutableStateOf<String?>(null)
        private set

    val toasts = ToastState()

    val password = TextFieldState()

    val working = Work(actionScope, Throwable::userMessage) { error = it }

    init {
        load()
    }

    /** 还不知道或者上次没取到时取一次 */
    fun load() {
        viewModelScope.launch { security.ensureTwoFactor() }
    }

    fun enable() {
        error = null
        working.start {
            secret = security.enableOtp(password.text.toString())
            password.clearText()
        }
    }

    /** 收起加进验证器的两步 */
    fun finishSetup() {
        secret = null
    }

    fun disable() {
        error = null
        working.start {
            security.disableOtp(password.text.toString())
            password.clearText()
            toasts.show(Toast.done("两步验证已关闭"))
        }
    }
}
