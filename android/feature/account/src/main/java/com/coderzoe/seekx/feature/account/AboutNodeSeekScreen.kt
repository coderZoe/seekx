package com.coderzoe.seekx.feature.account

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.ui.GROUP_CARD_GAP
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.openOrToast
import com.coderzoe.seekx.ui.rememberToastState
import com.coderzoe.seekx.ui.siteIconTile

/** 站点图标垫的大小、圆角和图标本身的大小 */
private val ICON_TILE = 84.dp
private val ICON_TILE_SHAPE = RoundedCornerShape(20.dp)
private val ICON_SIZE = 68.dp

/**
 * 关于 NodeSeek：站点图标、名字和一句介绍（取自站长写的"NodeSeek旨在为主机爱好者打造高品质社区"），
 * 下面站点的介绍、隐私协议和服务条款、商家申请规则三篇帖子在 app 里打开，再下面一张是站点页脚里的官方地址和"联系我们"
 */
@Composable
fun AboutNodeSeekScreen(onBack: () -> Unit, onOpenPost: (PostTarget) -> Unit) {
    val context = LocalContext.current
    val toasts = rememberToastState()
    val intro = NodeSeek.INTRO
    IntroPage("关于 NodeSeek", onBack, snackbar = { ToastHost(toasts) }) {
        IntroCard(
            hero = {
                Box(Modifier.size(ICON_TILE).clip(ICON_TILE_SHAPE).background(MaterialTheme.colorScheme.siteIconTile), contentAlignment = Alignment.Center) {
                    AsyncImage(model = intro.ICON_URL, contentDescription = null, modifier = Modifier.size(ICON_SIZE))
                }
                IntroName("NodeSeek")
                IntroCaption("主机爱好者的高品质社区")
            },
        ) {
            ValueRow("关于本站", null) { onOpenPost(PostTarget(intro.ABOUT_POST)) }
            SettingDivider()
            ValueRow("隐私协议和服务条款", null) { onOpenPost(PostTarget(intro.TERMS_POST)) }
            SettingDivider()
            ValueRow("商家申请规则", null) { onOpenPost(PostTarget(intro.PROVIDER_RULES_POST)) }
        }
        GroupCard(Modifier.padding(bottom = GROUP_CARD_GAP)) {
            ValueRow("官方网站", intro.WEBSITE_NAME) { context.openOrToast(intro.WEBSITE, toasts::show) }
            SettingDivider()
            ValueRow("电报频道", "@${intro.TELEGRAM_CHANNEL}") { context.openTelegram(intro.TELEGRAM_CHANNEL, toasts::show) }
            SettingDivider()
            ValueRow("电报群组", "@${intro.TELEGRAM_GROUP}") { context.openTelegram(intro.TELEGRAM_GROUP, toasts::show) }
            SettingDivider()
            ValueRow("联系电报", "@${intro.CONTACT_TELEGRAM}") { context.openTelegram(intro.CONTACT_TELEGRAM, toasts::show) }
            SettingDivider()
            ValueRow("联系邮箱", intro.CONTACT_EMAIL) { context.openOrToast("mailto:${intro.CONTACT_EMAIL}", toasts::show) }
        }
    }
}

/**
 * 在电报 app 里打开 name 这个频道、群组或账号，没装电报时用浏览器打开 t.me 上的同一个地址。
 * 不直接开 t.me 网址：用户没给电报开"打开支持的链接"时，系统会把它交给浏览器
 */
private fun Context.openTelegram(name: String, onToast: (Toast) -> Unit) {
    val intro = NodeSeek.INTRO
    try {
        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(intro.telegramAppUrl(name))))
    } catch (_: ActivityNotFoundException) {
        openOrToast(intro.telegramUrl(name), onToast)
    }
}
