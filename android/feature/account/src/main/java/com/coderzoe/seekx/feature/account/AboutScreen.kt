package com.coderzoe.seekx.feature.account

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.GROUP_CARD_GAP
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.ProgressBar
import com.coderzoe.seekx.ui.SeekXLogo
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.SettingRow
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.openOrToast
import com.coderzoe.seekx.ui.rememberToastState
import com.coderzoe.seekx.ui.SettingFocus
import com.coderzoe.seekx.ui.SettingFocusRequest
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

/** 开发者在 NodeSeek 上的账号，"问题反馈"进和开发者的私信 */
private const val DEVELOPER_UID = 53104L
private const val DEVELOPER_NAME = "coderZoe"

private const val SOURCE_URL = "https://github.com/coderZoe/seekx"
private const val COPYRIGHT = "© 2026 coderZoe"

/** Google Play 商店 app 的包名，和商店网页版上 app 页面的地址 */
private const val PLAY_STORE_PACKAGE = "com.android.vending"
private const val PLAY_STORE_PAGE = "https://play.google.com/store/apps/details?id="

/** 检查更新那一行的转圈和下载时底下那条进度条 */
private val SPINNER_SIZE = 18.dp
private val DOWNLOAD_BAR_HEIGHT = 2.dp

/** 标志的大小，宽高比照 [SeekXLogo] 的 132:156 */
private val LOGO_WIDTH = 96.dp
private val LOGO_HEIGHT = 113.dp

/** 关于页上写的版本：版本号和第几版 */
class AppVersion(val name: String, val code: Int)

/**
 * 关于页（照小红书的"关于小红书"）：会转的标志、名字、版本和 SeekX 自己的几项在一张卡上，下面一张隐私政策和开源许可，页脚写开源的第三方客户端和版权。
 * 检查更新问 Google Play 有没有新版本、后台下载（[AppUpdates]），问不了 Play 时和鼓励一下一样去 Play 上 app 的页面；问题反馈是和开发者的私信，私信要登录，没登录时不显示
 */
@Composable
fun AboutScreen(
    forum: Forum,
    updates: AppUpdates,
    version: AppVersion,
    focus: String?,
    onBack: () -> Unit,
    onOpenChat: (uid: Long, name: String) -> Unit,
    onOpenNodeSeek: () -> Unit,
    onOpenPrivacy: () -> Unit,
    onOpenLicenses: () -> Unit,
) {
    val context = LocalContext.current
    val toasts = rememberToastState()
    val session by forum.login.session.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    val updateFlow = rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) {}
    val onUpdate: () -> Unit = {
        if (updates.state == UpdateState.Downloaded) {
            updates.install()
        } else {
            scope.launch {
                when (updates.check(updateFlow)) {
                    CheckResult.Latest -> toasts.show(Toast.hint("已是最新版本"))
                    CheckResult.NoPlay -> context.openStorePage(toasts::show)
                    CheckResult.NoAnswer -> toasts.show(Toast.failed("连不上 Google Play"))
                    CheckResult.Handled -> Unit
                }
            }
        }
    }
    SettingFocus(focus?.let(::SettingFocusRequest)) {
        IntroPage("关于", onBack, snackbar = { ToastHost(toasts) }) {
            IntroCard(
                hero = {
                    SeekXLogo(Modifier.size(LOGO_WIDTH, LOGO_HEIGHT))
                    IntroName("SeekX")
                    IntroCaption("v${version.name} (${version.code})")
                },
            ) {
                UpdateRow(updates.state, onUpdate)
                SettingDivider()
                ValueRow("鼓励一下", null) { context.openStorePage(toasts::show) }
                if (session.user != null) {
                    SettingDivider()
                    ValueRow("问题反馈", null) { onOpenChat(DEVELOPER_UID, DEVELOPER_NAME) }
                }
                SettingDivider()
                ValueRow("源码仓库", null) { context.openOrToast(SOURCE_URL, toasts::show) }
                SettingDivider()
                ValueRow("关于 NodeSeek", null, onClick = onOpenNodeSeek)
            }
            GroupCard(Modifier.padding(bottom = GROUP_CARD_GAP)) {
                ValueRow("隐私政策", null, onClick = onOpenPrivacy)
                SettingDivider()
                ValueRow("开源许可", null, onClick = onOpenLicenses)
            }
        }
    }
}

/** "检查更新"那一行：问 Play 时转圈，下载中写进度、底下一条细进度条，下好了写"已下载，点击安装"；转圈和下载中时点了没反应 */
@Composable
private fun UpdateRow(state: UpdateState, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    when (state) {
        UpdateState.Idle -> ValueRow("检查更新", null, onClick = onClick)
        UpdateState.Checking -> SettingRow("检查更新") { ArcSpinner(SPINNER_SIZE, scheme.primary) }
        is UpdateState.Downloading -> Box {
            SettingRow("检查更新") {
                val percent = state.progress?.let { " ${(it * 100).roundToInt()}%" }.orEmpty()
                Text("下载中$percent", style = MaterialTheme.typography.bodyMedium, color = scheme.onSurfaceVariant)
            }
            ProgressBar(
                state.progress ?: 0f,
                Modifier.align(Alignment.BottomCenter).padding(horizontal = 16.dp).fillMaxWidth().height(DOWNLOAD_BAR_HEIGHT),
            )
        }
        UpdateState.Downloaded -> ValueRow("检查更新", "已下载，点击安装", onClick = onClick)
        UpdateState.Failed -> ValueRow("检查更新", "下载失败", onClick = onClick)
    }
}

/** 关于页和关于 NodeSeek 页的样子：卡片从上往下排，页脚跟在最后一张卡片下面 */
@Composable
internal fun IntroPage(title: String, onBack: () -> Unit, snackbar: @Composable () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val scroll = rememberScrollState()
    Scaffold(
        topBar = {
            TopBar(
                title = { Text(title) },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = snackbar,
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Column(
            Modifier.padding(padding).fillMaxSize().verticalScroll(scroll).padding(top = GROUP_CARD_GAP),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            content()
            IntroFooter()
        }
    }
}

/** 顶上的那张卡：hero 是居中的图标、名字和一行小字，和下面的条目隔一条细线 */
@Composable
internal fun IntroCard(hero: @Composable ColumnScope.() -> Unit, rows: @Composable () -> Unit) {
    GroupCard(Modifier.padding(bottom = GROUP_CARD_GAP)) {
        Column(Modifier.fillMaxWidth().padding(top = 30.dp, bottom = 26.dp), horizontalAlignment = Alignment.CenterHorizontally, content = hero)
        HorizontalDivider(color = MaterialTheme.colorScheme.hairline)
        rows()
    }
}

@Composable
internal fun IntroName(text: String) {
    Text(text, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 10.dp))
}

@Composable
internal fun IntroCaption(text: String) {
    Text(text, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.outline, modifier = Modifier.padding(top = 4.dp))
}

@Composable
private fun IntroFooter() {
    Text(
        "开源的 NodeSeek 第三方客户端\n$COPYRIGHT",
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.outline,
        textAlign = TextAlign.Center,
        modifier = Modifier.padding(top = 8.dp, bottom = 22.dp, start = 16.dp, end = 16.dp),
    )
}

/** 打开 app 在 Google Play 上的页面：手机装了 Play 商店就在商店里打开，没装时用浏览器打开网页版 */
private fun Context.openStorePage(onToast: (Toast) -> Unit) {
    val store = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$packageName")).setPackage(PLAY_STORE_PACKAGE)
    try {
        startActivity(store)
    } catch (_: ActivityNotFoundException) {
        openOrToast(PLAY_STORE_PAGE + packageName, onToast)
    }
}
