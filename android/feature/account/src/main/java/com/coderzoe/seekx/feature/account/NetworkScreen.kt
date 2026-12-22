package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.coderzoe.seekx.data.CheckedSite
import com.coderzoe.seekx.data.ConnectionMode
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.SiteStatus
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.GROUP_CARD_GAP
import com.coderzoe.seekx.ui.GROUP_CARD_MARGIN
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.SettingRow
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.noticeTile
import com.coderzoe.seekx.ui.onNoticeTile
import com.coderzoe.seekx.ui.onNoticeTileVariant
import com.coderzoe.seekx.ui.pageWidth
import com.coderzoe.seekx.ui.SettingFocus
import com.coderzoe.seekx.ui.SettingFocusRequest

/** 第一张卡离标题栏多远，和 Telegram、邮箱这些设置页一样 */
private val TOP_GAP = 12.dp
private val BANNER_SHAPE = RoundedCornerShape(16.dp)
private val SPINNER_SIZE = 18.dp

/**
 * 网络配置：选了直连、手机又开着代理/VPN 时最上面一条提示；三种连法（免代理直连、App 代理、系统网络）选一种，选中的打勾，正在直连时直连下面写"正在直连"，
 * 还没存过 App 代理时点它先去代理服务器页；选了直连时下面是 Cloudflare 地址，选了 App 代理时是代理服务器；
 * 每个站点一行写它的域名，测完右边写用时或卡在哪，点进去看每一步；最下面测试连接（几个站点同时测）
 */
@Composable
fun NetworkScreen(forum: Forum, focus: String?, onBack: () -> Unit, onOpenCloudflare: () -> Unit, onOpenProxy: () -> Unit, onOpenSite: (CheckedSite) -> Unit) {
    val network = forum.network
    val mode by network.mode.collectAsStateWithLifecycle()
    val inEffect by network.inEffect.collectAsStateWithLifecycle()
    val proxied by network.proxied.collectAsStateWithLifecycle()
    val server by network.proxyServer.collectAsStateWithLifecycle()
    val choice by network.nodes.choice.collectAsStateWithLifecycle()
    val auto by network.nodes.auto.collectAsStateWithLifecycle()
    val sites by network.sites.collectAsStateWithLifecycle()
    val scroll = rememberScrollState()
    val toasts = remember { ToastState() }
    val checking = sites.values.any { it == SiteStatus.Checking }

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("网络配置") },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        SettingFocus(focus?.let(::SettingFocusRequest)) {
            Column(Modifier.padding(padding).fillMaxSize().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
                if (mode == ConnectionMode.Direct && proxied) ProxyBanner(Modifier.padding(top = 8.dp, bottom = GROUP_CARD_GAP)) else Spacer(Modifier.height(TOP_GAP))
                GroupCard {
                    ConnectionMode.entries.forEachIndexed { index, option ->
                        if (index > 0) SettingDivider()
                        val subtitle = "正在直连".takeIf { option == ConnectionMode.Direct && inEffect == ConnectionMode.Direct }
                        SettingRow(option.title, Modifier.clickable { if (option == ConnectionMode.Proxy && server == null) onOpenProxy() else network.choose(option) }, subtitle = subtitle) {
                            if (option == mode) Chosen()
                        }
                    }
                }
                val proxy = server
                when {
                    mode == ConnectionMode.Direct -> SettingsCard { ValueRow("Cloudflare 地址", cloudflareLabel(choice, auto), onClick = onOpenCloudflare) }
                    mode == ConnectionMode.Proxy && proxy != null -> SettingsCard { ValueRow("代理服务器", proxy.label, onClick = onOpenProxy) }
                }
                Spacer(Modifier.height(GROUP_CARD_GAP))
                GroupCard(Modifier.padding(bottom = 16.dp)) {
                    CheckedSite.entries.forEach { site ->
                        SiteRow(site, sites.getValue(site)) { onOpenSite(site) }
                        SettingDivider()
                    }
                    ActionRow(
                        text = when {
                            checking -> "正在测试…"
                            sites.values.any { it is SiteStatus.Checked } -> "重新测试"
                            else -> "测试连接"
                        },
                        color = MaterialTheme.colorScheme.primary,
                        enabled = !checking,
                        onClick = network::checkSites,
                    )
                }
            }
        }
    }
}

/** 连法下面那张卡：它自己的设置 */
@Composable
private fun SettingsCard(content: @Composable () -> Unit) {
    Spacer(Modifier.height(GROUP_CARD_GAP))
    GroupCard { content() }
}

/** 网络配置几页里选中的那一行右边的勾 */
@Composable
internal fun Chosen() {
    Icon(Icons.Filled.Check, contentDescription = "已选", tint = MaterialTheme.colorScheme.primary)
}

/** 选了直连、手机又开着代理/VPN 时最上面的一条 */
@Composable
private fun ProxyBanner(modifier: Modifier = Modifier) {
    val scheme = MaterialTheme.colorScheme
    Row(
        modifier
            .pageWidth()
            .padding(horizontal = GROUP_CARD_MARGIN)
            .background(scheme.noticeTile, BANNER_SHAPE)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(painterResource(R.drawable.ic_vpn_lock), contentDescription = null, tint = scheme.onNoticeTile, modifier = Modifier.size(24.dp))
        Spacer(Modifier.width(12.dp))
        Column {
            Text("检测到代理/VPN", style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold, color = scheme.onNoticeTile)
            Text("直连暂停，请求经系统代理/VPN 发出", style = MaterialTheme.typography.bodySmall, color = scheme.onNoticeTileVariant)
        }
    }
}

/** 一个站点：名字和域名（一个域名一行）；测着时右边转圈，测完写用时或卡在哪，能点进去看每一步 */
@Composable
private fun SiteRow(site: CheckedSite, status: SiteStatus, onOpen: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val checked = status as? SiteStatus.Checked
    SettingRow(site.label, if (checked != null) Modifier.clickable(onClick = onOpen) else Modifier, subtitle = site.hosts.joinToString("\n")) {
        when (status) {
            SiteStatus.Untested -> Unit
            SiteStatus.Checking -> ArcSpinner(SPINNER_SIZE, scheme.primary)
            is SiteStatus.Checked -> {
                val failure = status.failure
                Text(
                    failure?.summary ?: "${status.ms} ms",
                    style = MaterialTheme.typography.bodyMedium,
                    color = if (failure != null) scheme.destructive else scheme.onSurfaceVariant,
                )
                Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = scheme.outline)
            }
        }
    }
}
