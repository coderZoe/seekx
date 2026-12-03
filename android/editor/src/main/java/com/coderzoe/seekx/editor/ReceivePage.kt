package com.coderzoe.seekx.editor

import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.Payments
import com.coderzoe.seekx.ui.FormField
import com.coderzoe.seekx.ui.R as UiR

private val STARDUST_ICON_SIZE = 16.dp

/** 插入收款码的整页表单，照网页的收款码生成器，收款人是我自己，能生成时才能点生成 */
@Composable
internal fun ReceivePage(text: TextFieldState, payments: Payments, onClose: () -> Unit) {
    val amount = rememberTextFieldState()
    val refId = rememberTextFieldState(NodeSeek.newReceiveRefId().toString())
    val description = rememberTextFieldState(NodeSeek.DEFAULT_RECEIVE_DESCRIPTION)
    var onetime by rememberSaveable { mutableStateOf(false) }
    val amountFocus = remember { FocusRequester() }
    val snippet = payments.snippet(refId.text.toString(), description.text.toString(), amount.text.toString(), onetime)

    fun generate() {
        text.insertSnippet(snippet ?: return)
        onClose()
    }

    InsertPage(title = "生成Stardust收款码", onClose = onClose, action = "生成付款码", onAction = ::generate, actionEnabled = snippet != null) {
        SectionLabel("数额")
        FormField(amount, Modifier.focusRequester(amountFocus), placeholder = "请输入数额", keyboardOptions = nextOrDone(last = false, number = true)) {
            Row(Modifier.padding(end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(painterResource(UiR.drawable.ic_stardust), contentDescription = null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(STARDUST_ICON_SIZE))
                Spacer(Modifier.width(4.dp))
                Text("星辰", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        SectionLabel("Ref ID")
        FormField(refId, placeholder = "请输入Ref ID (正整数)", keyboardOptions = nextOrDone(last = false, number = true))
        SectionLabel("备注")
        FormField(description, placeholder = "请输入备注", keyboardOptions = nextOrDone(last = true))
        SwitchRow("一次性付款", onetime) { onetime = it }
    }

    LaunchedEffect(Unit) { amountFocus.requestFocus() }
}
