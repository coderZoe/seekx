package com.coderzoe.seekx.feature.messages

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.coderzoe.seekx.data.BoundTelegram
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.InboxKind
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.GROUP_CARD_GAP
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.SwitchRow
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.SettingFocus
import com.coderzoe.seekx.ui.SettingFocusRequest

/**
 * 消息通知的设置：通知整个被关掉时最上面一条提示；每种消息一个开关，关掉的那种不发；
 * 铃声、横幅和锁屏这些怎么提醒，点一行去系统里 SeekX 的通知设置；Telegram 提醒
 */
@Composable
fun NotificationSettingsScreen(forum: Forum, focus: String?, onBack: () -> Unit, onOpenTelegram: () -> Unit) {
    val context = LocalContext.current
    val allowed = rememberNotificationsAllowed()
    val enable = rememberEnableNotifications(forum.settings)
    val muted by forum.settings.mutedKinds.collectAsStateWithLifecycle()
    val telegram by forum.accountSecurity.telegram.collectAsStateWithLifecycle()
    val scroll = rememberScrollState()

    LaunchedEffect(Unit) { forum.accountSecurity.ensureTelegram() }

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("消息通知") },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        SettingFocus(focus?.let(::SettingFocusRequest)) {
            Column(Modifier.padding(padding).fillMaxSize().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
                if (allowed) {
                    Spacer(Modifier.height(TOP_GAP))
                } else {
                    NotificationTip("通知已关闭，收不到提醒", enable, Modifier.padding(top = 8.dp, bottom = TOP_GAP))
                }
                GroupCard {
                    InboxKind.entries.forEachIndexed { index, kind ->
                        if (index > 0) SettingDivider()
                        SwitchRow(kind.label, kind !in muted, { forum.settings.setNotified(kind, it) })
                    }
                }
                Spacer(Modifier.height(GROUP_CARD_GAP))
                GroupCard {
                    ValueRow("铃声、横幅和锁屏", null) { context.openNotificationSettings() }
                }
                Spacer(Modifier.height(GROUP_CARD_GAP))
                GroupCard(Modifier.padding(bottom = 16.dp)) {
                    ValueRow("Telegram 提醒", telegram.label, onClick = onOpenTelegram)
                }
            }
        }
    }
}

/** 第一张卡离标题栏多远，和 Telegram、邮箱这些设置页一样 */
private val TOP_GAP = 12.dp

private val BoundTelegram.label: String?
    get() = when (this) {
        is BoundTelegram.Bound -> "已绑定"
        BoundTelegram.Unbound -> "未绑定"
        BoundTelegram.Unknown, is BoundTelegram.Failed -> null
    }
