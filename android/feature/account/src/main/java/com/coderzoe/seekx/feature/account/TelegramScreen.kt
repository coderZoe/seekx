package com.coderzoe.seekx.feature.account

import android.view.ViewGroup
import android.webkit.WebView
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.AccountSecurity
import com.coderzoe.seekx.data.BoundTelegram
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.ActionSheet
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.BottomPanel
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.GROUP_CARD_GAP
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.ListLoading
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.pageWidth
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** "解除绑定"那一行多高，和"我"页的退出登录一样 */
private val UNBIND_ROW_HEIGHT = 52.dp

/** Telegram 的授权页占窗口高度的多少，填手机号时上面还露出一点原来的页面 */
private const val AUTH_PAGE_HEIGHT = 0.75f

/** 没绑定时的说明，网页的原话 */
private const val UNBOUND_NOTE = "暂未绑定 Telegram，绑定 Telegram 后可以及时提醒未读消息"

/**
 * Telegram 提醒，照网页设置页"联系方式"里的 Telegram：没绑定时是网页的说明和"立即绑定"，
 * 绑定时 Telegram 的授权页从底部升起，授权完自己收起；绑了以后照邮箱页的"当前邮箱"一行写 Telegram 账号的名字，下面是"解除绑定"，解绑前先确认
 */
@Composable
fun TelegramScreen(forum: Forum, onBack: () -> Unit) {
    val vm: TelegramViewModel = viewModel { TelegramViewModel(forum.accountSecurity) }
    val telegram by vm.telegram.collectAsStateWithLifecycle()
    val authPage by vm.authPage.collectAsStateWithLifecycle()
    var confirmingUnbind by remember { mutableStateOf(false) }
    val scroll = rememberScrollState()

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("Telegram") },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(vm.toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Column(Modifier.padding(padding).fillMaxSize().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
            val width = Modifier.pageWidth().padding(horizontal = 16.dp)
            when (val state = telegram) {
                BoundTelegram.Unknown -> ListLoading(width.padding(top = 24.dp))
                is BoundTelegram.Failed -> ListNote(state.reason, width.padding(top = 24.dp), action = "重试", onAction = vm::load)
                BoundTelegram.Unbound -> {
                    Text(
                        UNBOUND_NOTE,
                        style = MaterialTheme.typography.bodyLarge,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                        modifier = width.padding(top = 28.dp),
                    )
                    PrimaryButton("立即绑定", vm::bind, width.padding(top = 20.dp), working = vm.working.running)
                }
                is BoundTelegram.Bound -> {
                    GroupCard(Modifier.padding(top = 12.dp)) { ValueRow("Telegram 账号", state.name?.takeIf { it.isNotEmpty() } ?: "已绑定") }
                    GroupCard(Modifier.padding(top = GROUP_CARD_GAP)) {
                        Box(
                            Modifier.fillMaxWidth().heightIn(min = UNBIND_ROW_HEIGHT).clickable(enabled = !vm.working.running) { confirmingUnbind = true },
                            contentAlignment = Alignment.Center,
                        ) {
                            Text("解除绑定", style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.destructive)
                        }
                    }
                }
            }
        }
    }

    authPage?.let { page -> AuthPanel(page, onClose = vm::closeAuth) }

    if (confirmingUnbind) {
        ActionSheet(
            title = null,
            message = "解除绑定后，有未读消息时不再通过 Telegram 提醒",
            onDismiss = { confirmingUnbind = false },
            actions = listOf(DialogAction("解除绑定", destructive = true, onClick = vm::unbind)),
        )
    }
}

/** 从底部升起的面板，里面是 Telegram 自己的授权页；关掉面板就是不绑了 */
@Composable
private fun AuthPanel(page: WebView, onClose: () -> Unit) {
    BottomPanel(onDismiss = onClose) { modal ->
        Row(Modifier.fillMaxWidth().padding(bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            PlainIconButton(onClick = { modal.dismiss(onClose) }) { Icon(Icons.Filled.Close, contentDescription = "关闭") }
            Text("绑定 Telegram", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            Box(Modifier.size(48.dp))
        }
        val height = with(LocalDensity.current) { (LocalWindowInfo.current.containerSize.height * AUTH_PAGE_HEIGHT).toDp() }
        AndroidView(
            factory = { page.apply { (parent as? ViewGroup)?.removeView(this) } },
            modifier = Modifier.fillMaxWidth().height(height),
        )
    }
}

/** Telegram 页的数据：进来时还不知道绑没绑就读一次；绑定和解绑同时只做一件，结果用网页的原话提示 */
internal class TelegramViewModel(private val security: AccountSecurity) : ViewModel() {
    val toasts = ToastState()
    val telegram: StateFlow<BoundTelegram> = security.telegram
    val authPage: StateFlow<WebView?> = security.telegramAuthPage
    val working = Work(viewModelScope, Throwable::userMessage) { toasts.show(Toast.failed(it)) }

    init {
        load()
    }

    fun load() {
        viewModelScope.launch { security.ensureTelegram() }
    }

    fun bind() = working.start {
        if (security.bindTelegram()) toasts.show(Toast.done(NodeSeek.TELEGRAM_BOUND))
    }

    fun closeAuth() = security.closeTelegramAuth()

    fun unbind() = working.start {
        security.unbindTelegram()
        toasts.show(Toast.done(NodeSeek.TELEGRAM_UNBOUND))
    }
}
