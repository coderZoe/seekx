package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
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
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.data.AccountSecurity
import com.coderzoe.seekx.data.BoundEmail
import com.coderzoe.seekx.data.BoundTelegram
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.TwoFactor
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.GROUP_CARD_GAP
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.LineIcon
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.groupedBackground
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** 账号与安全页：修改密码、两步验证（右边写开没开）一组，邮箱（右边写绑定的邮箱）、Telegram（右边写绑没绑）一组，最近登录一组 */
@Composable
fun AccountSecurityScreen(
    forum: Forum,
    onBack: () -> Unit,
    onOpenPassword: () -> Unit,
    onOpenTwoFactor: () -> Unit,
    onOpenEmail: () -> Unit,
    onOpenTelegram: () -> Unit,
    onOpenSignIns: () -> Unit,
) {
    val vm: AccountSecurityViewModel = viewModel { AccountSecurityViewModel(forum.accountSecurity) }
    val twoFactor by vm.twoFactor.collectAsStateWithLifecycle()
    val email by vm.email.collectAsStateWithLifecycle()
    val telegram by vm.telegram.collectAsStateWithLifecycle()
    val scroll = rememberScrollState()
    Scaffold(
        topBar = {
            TopBar(
                title = { Text("账号与安全") },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Column(Modifier.padding(padding).fillMaxSize().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
            GroupCard(Modifier.padding(top = 12.dp)) {
                ValueRow("修改密码", null, icon = { LineIcon(painterResource(R.drawable.ic_line_vpn_key)) }, onClick = onOpenPassword)
                SettingDivider(indented = true)
                ValueRow("两步验证", twoFactor.label, icon = { LineIcon(painterResource(R.drawable.ic_line_verified_user)) }, onClick = onOpenTwoFactor)
            }
            GroupCard(Modifier.padding(top = GROUP_CARD_GAP)) {
                ValueRow("邮箱", email.label, icon = { LineIcon(painterResource(R.drawable.ic_line_mail)) }, onClick = onOpenEmail)
                SettingDivider(indented = true)
                ValueRow("Telegram", telegram.label, icon = { LineIcon(painterResource(R.drawable.ic_line_send)) }, onClick = onOpenTelegram)
            }
            GroupCard(Modifier.padding(top = GROUP_CARD_GAP)) {
                ValueRow("最近登录", null, icon = { LineIcon(painterResource(R.drawable.ic_row_history)) }, onClick = onOpenSignIns)
            }
        }
    }
}

/** 两步验证那一行右边写的字，还不知道或者没取到时不写 */
private val TwoFactor.label: String?
    get() = when (this) {
        TwoFactor.On -> "已启用"
        TwoFactor.Off -> "未启用"
        TwoFactor.Unknown, is TwoFactor.Failed -> null
    }

/** 邮箱那一行右边写的字：打了码的绑定邮箱，没绑定时"未绑定"，还不知道或者没读到时不写 */
private val BoundEmail.label: String?
    get() = when (this) {
        is BoundEmail.Known -> address?.let(::maskedEmail) ?: "未绑定"
        BoundEmail.Unknown, is BoundEmail.Failed -> null
    }

/** Telegram 那一行右边写的字：绑了写 Telegram 的名字（还没取到时"已绑定"），没绑定时"未绑定"，还不知道或者没读到时不写 */
private val BoundTelegram.label: String?
    get() = when (this) {
        is BoundTelegram.Bound -> name?.takeIf { it.isNotEmpty() } ?: "已绑定"
        BoundTelegram.Unbound -> "未绑定"
        BoundTelegram.Unknown, is BoundTelegram.Failed -> null
    }

/** 账号与安全页的数据：进来时重新取两步验证开没开、重新读绑定的邮箱和 Telegram */
internal class AccountSecurityViewModel(security: AccountSecurity) : ViewModel() {
    val twoFactor: StateFlow<TwoFactor> = security.twoFactor
    val email: StateFlow<BoundEmail> = security.email
    val telegram: StateFlow<BoundTelegram> = security.telegram

    init {
        viewModelScope.launch { security.refreshTwoFactor() }
        viewModelScope.launch { security.refreshContact() }
    }
}
