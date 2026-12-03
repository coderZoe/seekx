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
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.SecondTab
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.LineIcon
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.groupedBackground

/** 快捷功能里的一项，照网页首页"快捷功能区"的顺序排；needsLogin 为 true 的登录后才有；alsoTab 不为 null 的也能放在底部栏首页右边那一格，放在那里时这里就不列出 */
enum class QuickTool(internal val needsLogin: Boolean, internal val alsoTab: SecondTab? = null) {
    Award(needsLogin = false, alsoTab = SecondTab.Award),
    Rulings(needsLogin = true),
    Lottery(needsLogin = false),
    Invite(needsLogin = true),
    Providers(needsLogin = false),
    Friends(needsLogin = false),
    ImageHost(needsLogin = true),
}

/** 现在能用的快捷功能：没登录时去掉要登录的，已经放在底部栏首页右边那一格的也去掉 */
@Composable
internal fun availableTools(forum: Forum): List<QuickTool> {
    val session by forum.login.session.collectAsStateWithLifecycle()
    val inBottomBar by forum.settings.secondTab.collectAsStateWithLifecycle()
    return QuickTool.entries.filter { (session.user != null || !it.needsLogin) && it.alsoTab != inBottomBar }
}

/** 快捷功能：一张卡，能用的一项一行 */
@Composable
fun QuickToolsScreen(forum: Forum, onBack: () -> Unit, onOpen: (QuickTool) -> Unit) {
    val tools = availableTools(forum)
    val scroll = rememberScrollState()
    Scaffold(
        topBar = {
            TopBar(
                title = { Text("快捷功能") },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Column(Modifier.padding(padding).fillMaxSize().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
            if (tools.isNotEmpty()) {
                GroupCard(Modifier.padding(top = 12.dp)) {
                    tools.forEachIndexed { index, tool ->
                        if (index > 0) SettingDivider(indented = true)
                        ToolRow(tool) { onOpen(tool) }
                    }
                }
            }
        }
    }
}

@Composable
private fun ToolRow(tool: QuickTool, onClick: () -> Unit) = when (tool) {
    QuickTool.Award -> ValueRow("推荐阅读", null, icon = { LineIcon(painterResource(R.drawable.ic_line_diamond)) }, onClick = onClick)
    QuickTool.Rulings -> ValueRow("管理记录", null, icon = { LineIcon(painterResource(R.drawable.ic_line_balance)) }, onClick = onClick)
    QuickTool.Lottery -> ValueRow("幸运抽奖", null, icon = { LineIcon(painterResource(R.drawable.ic_line_redeem)) }, onClick = onClick)
    QuickTool.Providers -> ValueRow("合作商家", null, icon = { LineIcon(painterResource(R.drawable.ic_line_handshake)) }, onClick = onClick)
    QuickTool.Friends -> ValueRow("友站链接", null, icon = { LineIcon(painterResource(R.drawable.ic_line_link)) }, onClick = onClick)
    QuickTool.ImageHost -> ValueRow("图床管理", null, icon = { LineIcon(painterResource(R.drawable.ic_line_photo_library)) }, onClick = onClick)
    QuickTool.Invite -> ValueRow("邀请好友", null, icon = { LineIcon(painterResource(R.drawable.ic_line_key)) }, onClick = onClick)
}
