package com.coderzoe.seekx.feature.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import com.coderzoe.seekx.data.Wallet
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.BottomPanel
import com.coderzoe.seekx.ui.ButtonPress
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.FieldBox
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.amount
import com.coderzoe.seekx.ui.compactBody
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.fill
import com.coderzoe.seekx.ui.solidButton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

private val QUICK_AMOUNTS = listOf(1, 10, 50)
private const val MAX_DIGITS = 9
private const val STARDUST_ICON = "stardust"
private val RECEIVER_AVATAR = 36.dp

/** 数额字大，上下多留一点 */
private val AMOUNT_PADDING = 14.dp
private val CHIP_SHAPE = RoundedCornerShape(10.dp)

/** 一次转账，放在主页的 ViewModel 里：填好数额先向站点确认收款人，用户在确认框里同意后才转出，打开时让钱包重新读一次余额 */
@Stable
internal class TransferState(private val wallet: Wallet, scope: CoroutineScope, actionScope: CoroutineScope, val uid: Long, private val onSent: (amount: Int) -> Unit) {
    private val work = Work(actionScope, Throwable::userMessage) { error = it }
    private val balanceWork = Work(scope, Throwable::userMessage) { error = it }

    /** 我现在的星辰数，还不知道时为 null */
    var stardust by mutableStateOf(wallet.balance.value?.stardust)
        private set

    /** 输入框里的文字，只有数字 */
    var input by mutableStateOf("")
        private set

    /** 能转出的数额，输入为空、为 0、超过余额或还不知道余额时为 null */
    val amount: Int? get() = input.toIntOrNull()?.takeIf { value -> stardust?.let { value in 1..it } == true }

    /** 正在向站点确认收款人或转出，这时面板不能关 */
    val busy: Boolean get() = work.running

    var error by mutableStateOf<String?>(null)
        private set

    /** 站点确认的收款人名字，有它时显示确认框 */
    var receiver by mutableStateOf<String?>(null)
        private set

    /** 转出去了，面板收起 */
    var sent by mutableStateOf(false)
        private set

    private val balanceJob: Job

    init {
        balanceJob = scope.launch { wallet.balance.collect { stardust = it?.stardust } }
        balanceWork.launch { wallet.refresh() }
    }

    fun enter(text: String) {
        input = text.filter(Char::isDigit).trimStart('0').take(MAX_DIGITS)
        error = null
    }

    fun prepare() {
        if (amount == null) return
        work.start {
            error = null
            receiver = wallet.prepareTransfer(uid)
        }
    }

    fun cancel() {
        receiver = null
    }

    fun confirm() {
        val value = amount ?: return
        receiver = null
        work.start {
            wallet.transfer(uid, value)
            sent = true
            onSent(value)
        }
    }

    /** 面板收起了，不再跟着余额 */
    fun close() {
        balanceJob.cancel()
    }
}

/** 给一个人转星辰的面板：收款人、数额、常用数额、我的余额和转账按钮，数额框打开就拿到焦点；转出后收起，再调 onDismiss */
@Composable
internal fun TransferPanel(state: TransferState, name: String, onDismiss: () -> Unit) {
    val amountFocus = remember { FocusRequester() }
    val scheme = MaterialTheme.colorScheme
    val stardust = state.stardust
    BottomPanel(onDismiss = onDismiss, dismissible = !state.busy) { modal ->
        LaunchedEffect(state.sent) { if (state.sent) modal.dismiss(onDismiss) }
        LaunchedEffect(amountFocus) { amountFocus.requestFocus() }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Avatar(state.uid, RECEIVER_AVATAR)
            Spacer(Modifier.width(10.dp))
            Column {
                Text("转账给 $name", style = MaterialTheme.typography.titleLarge)
                Text("uid ${state.uid}", style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant)
            }
        }
        Spacer(Modifier.height(20.dp))
        AmountField(state.input, state::enter, amountFocus)
        Spacer(Modifier.height(14.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            QUICK_AMOUNTS.forEach { value ->
                QuickAmount("$value", selected = state.input == "$value", Modifier.weight(1f)) { state.enter("$value") }
            }
            QuickAmount("全部", selected = stardust != null && stardust > 0 && state.input == "$stardust", Modifier.weight(1f)) {
                stardust?.let { state.enter("$it") }
            }
        }
        Spacer(Modifier.height(8.dp))
        Row {
            Text(stardust?.let { "我的星辰 $it" }.orEmpty(), style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant, modifier = Modifier.weight(1f))
            Text("转出后不可退回", style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant)
        }
        state.error?.let { error ->
            Spacer(Modifier.height(8.dp))
            Text(error, style = MaterialTheme.typography.bodySmall, color = scheme.destructive)
        }
        Spacer(Modifier.height(22.dp))
        CapsuleButton(
            "转账",
            state::prepare,
            Modifier.fillMaxWidth(),
            size = ButtonSize.Large,
            look = scheme.solidButton,
            enabled = state.amount != null,
            busy = state.busy,
        )
    }

    state.receiver?.let { receiver ->
        ConfirmDialog(
            amount = state.input,
            receiver = receiver,
            onCancel = state::cancel,
            onConfirm = state::confirm,
        )
    }
}

/** 数额输入框：大号数字，后面写着"星辰"，用数字键盘 */
@Composable
private fun AmountField(input: String, onInput: (String) -> Unit, focus: FocusRequester) {
    val scheme = MaterialTheme.colorScheme
    FieldBox {
        BasicTextField(
            value = input,
            onValueChange = onInput,
            singleLine = true,
            textStyle = MaterialTheme.typography.amount.copy(color = scheme.onSurface),
            cursorBrush = SolidColor(scheme.primary),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            modifier = Modifier.weight(1f).padding(vertical = AMOUNT_PADDING).focusRequester(focus),
            decorationBox = { field ->
                Box {
                    if (input.isEmpty()) Text("0", style = MaterialTheme.typography.amount, color = scheme.outline)
                    field()
                }
            },
        )
        Text("星辰", style = MaterialTheme.typography.bodyMedium, color = scheme.onSurfaceVariant)
    }
}

@Composable
private fun QuickAmount(label: String, selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Box(
        modifier
            .minimumInteractiveComponentSize()
            .clip(CHIP_SHAPE)
            .clickable(interactionSource = null, indication = ButtonPress, role = Role.Button, onClick = onClick)
            .background(if (selected) scheme.primaryContainer else scheme.fill)
            .padding(vertical = 8.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = if (selected) scheme.onPrimaryContainer else scheme.onSurface)
    }
}

/** 和网页的确认框说法一致，数额后面是星辰的图标；名字用站点确认时返回的 */
@Composable
private fun ConfirmDialog(amount: String, receiver: String, onCancel: () -> Unit, onConfirm: () -> Unit) {
    val accent = MaterialTheme.colorScheme.primary
    Alert(
        onDismiss = onCancel,
        title = "是否转账星辰币？",
        actions = listOf(DialogAction("取消") {}, DialogAction("确认", onClick = onConfirm)),
    ) {
        Text(
                text = buildAnnotatedString {
                    append("转账 $amount ")
                    appendInlineContent(STARDUST_ICON)
                    append(" 给 $receiver，不可退回")
                },
                inlineContent = mapOf(
                    STARDUST_ICON to InlineTextContent(Placeholder(1.em, 1.em, PlaceholderVerticalAlign.TextCenter)) {
                        Icon(painterResource(UiR.drawable.ic_stardust), contentDescription = "星辰", tint = accent)
                    },
                ),
            style = MaterialTheme.typography.compactBody,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth(),
        )
    }
}
