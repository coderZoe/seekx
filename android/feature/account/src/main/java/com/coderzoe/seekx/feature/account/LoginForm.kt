package com.coderzoe.seekx.feature.account

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.InputTransformation
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.maxLength
import androidx.compose.foundation.text.input.then
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.autofill.ContentType
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentType
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.SmsChallenge
import com.coderzoe.seekx.data.WebSignIn
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.FormField
import com.coderzoe.seekx.ui.PasswordField
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.SeekXLogo
import com.coderzoe.seekx.ui.TickRow
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.brandName
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.fill
import com.coderzoe.seekx.ui.rememberCopyText
import com.coderzoe.seekx.ui.R as UiR

private val LOGO_WIDTH = 118.dp
private val LOGO_HEIGHT = 139.dp
private val FIELD_GAP = 12.dp
private val CODE_BOX_WIDTH = 44.dp
private val CODE_BOX_HEIGHT = 54.dp
private val CODE_BOX_SHAPE = RoundedCornerShape(12.dp)
private val SMS_CARD_SHAPE = RoundedCornerShape(16.dp)
private val COUNTRY_CODE_WIDTH = 96.dp
private val SPINNER = 18.dp
private val COPY_ICON = 20.dp

/** 登录首页：标志、名字，账号密码，记住密码，登录，下面换邮箱、短信登录。note 是为什么来登录页（比如登录已失效），红字放在名字下面；order 交给入场动画排先后 */
@Composable
internal fun PasswordStep(vm: LoginViewModel, note: String?, entrance: Modifier.(order: Int) -> Modifier) {
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        SeekXLogo(Modifier.padding(top = 8.dp).width(LOGO_WIDTH).height(LOGO_HEIGHT))
        Text("SeekX", style = MaterialTheme.typography.brandName, modifier = Modifier.padding(top = 6.dp).entrance(1))
        if (note != null) {
            Text(note, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.destructive, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 8.dp).entrance(2))
        } else {
            Text("NodeSeek 第三方客户端", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 4.dp).entrance(2))
        }
    }
    Column(Modifier.padding(top = 30.dp).entrance(3), verticalArrangement = Arrangement.spacedBy(FIELD_GAP)) {
        FormField(
            state = vm.username,
            placeholder = "用户名 / 邮箱",
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next, autoCorrectEnabled = false),
            modifier = Modifier.semantics { contentType = ContentType.Username },
        )
        PasswordField(
            state = vm.password,
            placeholder = "密码",
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done),
            onKeyboardAction = { vm.signIn() },
            modifier = Modifier.semantics { contentType = ContentType.Password },
        )
    }
    TickRow(vm.rememberPassword, { vm.rememberPassword = it }, Modifier.padding(top = 4.dp).minimumInteractiveComponentSize().entrance(4)) {
        Text("记住密码", style = MaterialTheme.typography.bodyMedium)
    }
    vm.error?.let { ErrorText(it, Modifier.padding(bottom = 6.dp)) }
    PrimaryButton("登录", vm::signIn, Modifier.padding(top = 6.dp).entrance(5), working = vm.busy)
    FlowRow(Modifier.fillMaxWidth().padding(top = 10.dp).entrance(6), horizontalArrangement = Arrangement.Center) {
        PlainTextButton("邮箱动态验证", vm::openEmail)
        PlainTextButton("短信动态验证", vm::openSms)
    }
}

/** 登录首页最底下：没有账号去注册，几种登录都走不通时在网页中登录；字大放不下时后一个整个换到下一行 */
@Composable
internal fun LoginFooter(onWeb: (WebSignIn) -> Unit, modifier: Modifier) {
    FlowRow(modifier.fillMaxWidth().padding(bottom = 12.dp), horizontalArrangement = Arrangement.Center, itemVerticalAlignment = Alignment.CenterVertically) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("没有账号？", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            PlainTextButton("注册", { onWeb(WebSignIn.Register) })
        }
        PlainTextButton("在网页中登录", { onWeb(WebSignIn.SignIn) })
    }
}

/** 两步验证：6 个格子，填满自己提交；站点给了改用邮箱的入口时下面多一行 */
@Composable
internal fun ColumnScope.TwoFactorStep(vm: LoginViewModel) {
    StepTitle("两步验证", "打开验证器，输入 ${vm.username.text} 的 6 位数字")
    CodeBoxes(vm.otp, failed = vm.error != null, onFilled = vm::submitOtp, modifier = Modifier.padding(top = 22.dp))
    vm.error?.let { ErrorText(it) }
    PrimaryButton("确认", vm::submitOtp, Modifier.padding(top = 18.dp), working = vm.busy, enabled = vm.otp.text.length == OTP_LENGTH)
    if (vm.emailFallback != null) {
        PlainTextButton("忘记两步验证？用邮箱登录", vm::useEmailInstead, Modifier.align(Alignment.CenterHorizontally).padding(top = 8.dp))
    }
}

/** 邮箱验证码登录：自己选的要填邮箱，发码按钮在邮箱框里；站点带过来邮箱的只填验证码，发码按钮在验证码框里，发到哪个邮箱打码写在上面；发码的结果写在验证码框下面 */
@Composable
internal fun ColumnScope.EmailStep(vm: LoginViewModel, step: LoginStep.Email) {
    val fixed = step.fixedEmail
    when {
        fixed == null -> StepTitle("邮箱动态验证", "用账号绑定的邮箱收验证码登录")
        step.required -> StepTitle("验证邮箱", "站点要求这次登录验证邮箱，验证码会发到 ${maskedEmail(fixed)}")
        else -> StepTitle("用邮箱登录", "验证码会发到 ${maskedEmail(fixed)}")
    }
    Column(Modifier.padding(top = 22.dp), verticalArrangement = Arrangement.spacedBy(FIELD_GAP)) {
        if (fixed == null) {
            FormField(
                vm.email,
                placeholder = "邮箱",
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, autoCorrectEnabled = false),
                trailing = { EmailCodeSendButton(vm.emailCode, vm::sendEmailCode) },
            )
            Column {
                FormField(vm.emailCode.field, placeholder = "验证码", keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
                EmailCodeNote(vm.emailCode)
            }
        } else {
            EmailCodeField(vm.emailCode, vm::sendEmailCode)
        }
    }
    vm.error?.let { ErrorText(it) }
    PrimaryButton("登录", vm::submitEmailCode, Modifier.padding(top = 18.dp), working = vm.busy, enabled = vm.emailCode.field.text.isNotBlank())
}

/** 短信动态验证：填手机号，用这个手机把 challenge 的内容发到站点的号码，再问站点收到没有 */
@Composable
internal fun ColumnScope.SmsStep(vm: LoginViewModel, challenge: SmsChallenge, onToast: (Toast) -> Unit) {
    val context = LocalContext.current
    val copy = rememberCopyText(onToast)
    StepTitle("短信动态验证", "用账号绑定的手机号发一条短信来验证")
    Row(Modifier.padding(top = 22.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        FormField(vm.countryCode, Modifier.width(COUNTRY_CODE_WIDTH), leadingIcon = Icons.Filled.Add, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
        FormField(vm.phone, Modifier.weight(1f), placeholder = "手机号", keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone))
    }
    Column(
        Modifier.padding(top = 14.dp).fillMaxWidth().clip(SMS_CARD_SHAPE).background(MaterialTheme.colorScheme.fill).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text("用这个手机号把下面的内容发出去", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        SmsValue("内容", challenge.content) { copy("短信内容", challenge.content) }
        SmsValue("发到", challenge.receiver) { copy("短信号码", challenge.receiver) }
        CapsuleButton(
            "去发短信",
            {
                val number = "+${challenge.receiverCountryCode}${challenge.receiverNumber}"
                val intent = Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:$number")).putExtra("sms_body", challenge.content)
                try {
                    context.startActivity(intent)
                } catch (e: ActivityNotFoundException) {
                    onToast(Toast.failed(NO_SMS_APP))
                }
            },
            Modifier.fillMaxWidth(),
        )
    }
    if (vm.busy) {
        Row(Modifier.fillMaxWidth().padding(top = 16.dp).heightIn(min = 50.dp), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
            ArcSpinner(SPINNER, MaterialTheme.colorScheme.primary)
            Text("正在核对，最多 1 分钟", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(start = 10.dp))
        }
    } else {
        vm.error?.let { ErrorText(it, Modifier.align(Alignment.CenterHorizontally).padding(top = 8.dp)) }
        PrimaryButton("我已发送", vm::checkSms, Modifier.padding(top = 12.dp))
    }
    if (challenge.receiverCountryCode != vm.countryCode.text.filter(Char::isDigit).toString()) {
        Text(
            "发往境外的号码，按运营商的国际短信收费",
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(top = 10.dp),
        )
    }
}

/** 没装短信 app 时的提示 */
private const val NO_SMS_APP = "没有找到能发短信的 app"

/** 一步的大标题和下面一句说明 */
@Composable
private fun StepTitle(title: String, hint: String) {
    Text(title, style = MaterialTheme.typography.headlineSmall, modifier = Modifier.padding(top = 14.dp))
    Text(hint, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 6.dp))
}

/** 短信卡片里的一行：左边小字说明，中间是要发的内容或号码，右边复制 */
@Composable
private fun SmsValue(label: String, value: String, onCopy: () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.width(48.dp))
        Text(value, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
        PlainIconButton(onClick = onCopy) {
            Icon(painterResource(UiR.drawable.ic_copy), contentDescription = "复制$label", tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(COPY_ICON))
        }
    }
}

/** 填验证码的一排格子：只收数字，最多 length 位，填满时调 onFilled；failed 时格子描红 */
@Composable
private fun CodeBoxes(state: TextFieldState, failed: Boolean, onFilled: () -> Unit, modifier: Modifier = Modifier, length: Int = OTP_LENGTH) {
    val scheme = MaterialTheme.colorScheme
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { focus.requestFocus() }
    LaunchedEffect(state) {
        snapshotFlow { state.text.length }.collect { if (it == length) onFilled() }
    }
    BasicTextField(
        state = state,
        inputTransformation = InputTransformation.maxLength(length).then { if (!asCharSequence().all(Char::isDigit)) revertAllChanges() },
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
        cursorBrush = SolidColor(scheme.primary),
        modifier = modifier.fillMaxWidth().focusRequester(focus),
        decorator = { field ->
            Box {
                Box(Modifier.alpha(0f).size(1.dp)) { field() }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    val text = state.text
                    repeat(length) { i ->
                        val edge = when {
                            failed -> scheme.destructive
                            i == text.length -> scheme.primary
                            else -> null
                        }
                        Box(
                            Modifier
                                .size(CODE_BOX_WIDTH, CODE_BOX_HEIGHT)
                                .clip(CODE_BOX_SHAPE)
                                .background(scheme.fill)
                                .then(if (edge != null) Modifier.border(if (failed) 1.5.dp else 2.dp, edge, CODE_BOX_SHAPE) else Modifier),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(text.getOrNull(i)?.toString().orEmpty(), style = MaterialTheme.typography.titleLarge)
                        }
                    }
                }
            }
        },
    )
}
