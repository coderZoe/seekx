package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.ReceiveCode
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.Bone
import com.coderzoe.seekx.ui.BottomPanel
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.ModalScope
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.ReceiveCard
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.amount
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.destructiveTile
import com.coderzoe.seekx.ui.doneTile
import com.coderzoe.seekx.ui.gained
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.softButton
import com.coderzoe.seekx.ui.solidButton

private val PAYEE_AVATAR = 44.dp
private val TITLE_ICON_SIZE = 16.dp
private val AMOUNT_ICON_SIZE = 21.dp
private val MEMO_SHAPE = RoundedCornerShape(14.dp)
private val RESULT_MARK_SIZE = 56.dp
private val RESULT_ICON_SIZE = 30.dp

/** 帖子正文里的收款码：登录后第一次显示时查付款情况、有"付款"按钮；没登录时只有收款码自带的内容 */
@Composable
internal fun PostReceiveCard(code: ReceiveCode, payments: PostPayments, loggedIn: Boolean) {
    if (loggedIn) LaunchedEffect(code) { payments.load(code) }
    ReceiveCard(
        code = code,
        stats = payments.stats(code),
        statsShown = loggedIn,
        onPay = if (loggedIn) ({ payments.pay(code) }) else null,
    )
}

/** 按收款码付款的面板，从底部升起，内容和字照网页付款页：确认收款人时先占位，确认时是标题和 Ref、收款人和数额、完整的备注、"取消""确认转账"，付完换成结果；正在付款时不能关 */
@Composable
internal fun PaymentPanel(payment: Payment, onConfirm: () -> Unit, onClose: () -> Unit) {
    val step = payment.step
    val sending = step is PaymentStep.Confirming && step.sending
    BottomPanel(onDismiss = onClose, dismissible = !sending) { modal ->
        when (step) {
            PaymentStep.Preparing -> PreparingBones()
            is PaymentStep.Confirming -> Confirm(payment.code, step, modal, onConfirm, onClose)
            is PaymentStep.Done -> Result(step, modal, onClose)
        }
    }
}

@Composable
private fun ColumnScope.Confirm(code: ReceiveCode, step: PaymentStep.Confirming, modal: ModalScope, onConfirm: () -> Unit, onClose: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(UiR.drawable.ic_stardust), contentDescription = null, tint = scheme.primary, modifier = Modifier.size(TITLE_ICON_SIZE))
        Spacer(Modifier.width(6.dp))
        Text("Stardust 转账确认", style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
        Text("Ref: ${code.refId}", style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant)
    }
    Spacer(Modifier.height(20.dp))
    Row(verticalAlignment = Alignment.CenterVertically) {
        Avatar(code.memberId, PAYEE_AVATAR)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(
                text = buildAnnotatedString {
                    append(nameOrUid(step.receiver, code.memberId))
                    withStyle(SpanStyle(fontSize = MaterialTheme.typography.bodySmall.fontSize, fontWeight = FontWeight.Normal, color = scheme.onSurfaceVariant)) {
                        append(" (uid:${code.memberId})")
                    }
                },
                style = MaterialTheme.typography.titleMedium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text("收款人", style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant)
        }
        Spacer(Modifier.width(12.dp))
        Text("${code.amount}", style = MaterialTheme.typography.amount, fontWeight = FontWeight.Bold)
        Spacer(Modifier.width(4.dp))
        Icon(painterResource(UiR.drawable.ic_stardust), contentDescription = "星辰", tint = scheme.primary, modifier = Modifier.size(AMOUNT_ICON_SIZE))
    }
    if (code.description.isNotEmpty()) {
        Spacer(Modifier.height(16.dp))
        Column(Modifier.fillMaxWidth().clip(MEMO_SHAPE).background(scheme.surfaceContainerHighest).padding(horizontal = 14.dp, vertical = 11.dp)) {
            Text("备注", style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant)
            Spacer(Modifier.height(3.dp))
            Text(code.description, style = MaterialTheme.typography.bodyLarge)
        }
    }
    Spacer(Modifier.height(20.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        CapsuleButton("取消", { modal.dismiss(onClose) }, Modifier.weight(1f), size = ButtonSize.Large, enabled = !step.sending)
        CapsuleButton("确认转账", onConfirm, Modifier.weight(1f), size = ButtonSize.Large, look = scheme.solidButton, busy = step.sending)
    }
}

/** 付完的结果：圆底上一个对勾或叉，说法照付款页，下面一个"关闭" */
@Composable
private fun ColumnScope.Result(step: PaymentStep.Done, modal: ModalScope, onClose: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val paid = step.outcome == PaymentOutcome.Paid
    Box(
        Modifier.align(Alignment.CenterHorizontally).size(RESULT_MARK_SIZE).clip(CircleShape).background(if (paid) scheme.doneTile else scheme.destructiveTile),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = if (paid) Icons.Filled.Check else Icons.Filled.Close,
            contentDescription = null,
            tint = if (paid) scheme.gained else scheme.destructive,
            modifier = Modifier.size(RESULT_ICON_SIZE),
        )
    }
    Spacer(Modifier.height(14.dp))
    Text(
        step.outcome.title,
        style = MaterialTheme.typography.titleLarge,
        textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth(),
    )
    Spacer(Modifier.height(6.dp))
    Text(step.message, style = MaterialTheme.typography.bodyMedium, color = scheme.onSurfaceVariant, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
    Spacer(Modifier.height(24.dp))
    CapsuleButton("关闭", { modal.dismiss(onClose) }, Modifier.fillMaxWidth(), size = ButtonSize.Large, look = scheme.softButton)
}

/** 向站点确认收款人时的占位，摆法和确认时一样，换成真的内容时不跳 */
@Composable
private fun PreparingBones() = Skeleton {
    Column { PreparingLayout() }
}

@Composable
private fun PreparingLayout() {
    Row(verticalAlignment = Alignment.CenterVertically) {
        TextBone(MaterialTheme.typography.titleMedium, Modifier.width(150.dp))
        Spacer(Modifier.weight(1f))
        TextBone(MaterialTheme.typography.bodySmall, Modifier.width(84.dp))
    }
    Spacer(Modifier.height(20.dp))
    Row(verticalAlignment = Alignment.CenterVertically) {
        Bone(Modifier.size(PAYEE_AVATAR), CircleShape)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            TextBone(MaterialTheme.typography.titleMedium, Modifier.width(140.dp))
            TextBone(MaterialTheme.typography.bodySmall, Modifier.width(44.dp))
        }
        TextBone(MaterialTheme.typography.amount, Modifier.width(48.dp))
    }
    Spacer(Modifier.height(16.dp))
    Bone(Modifier.fillMaxWidth().height(64.dp), MEMO_SHAPE)
    Spacer(Modifier.height(20.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Bone(Modifier.weight(1f).height(ButtonSize.Large.height), CircleShape)
        Bone(Modifier.weight(1f).height(ButtonSize.Large.height), CircleShape)
    }
}
