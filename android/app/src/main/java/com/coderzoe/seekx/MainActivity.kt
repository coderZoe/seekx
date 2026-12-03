package com.coderzoe.seekx

import android.app.UiModeManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.lifecycleScope
import com.coderzoe.seekx.data.Appearance
import com.coderzoe.seekx.feature.messages.MessageNotifications
import com.coderzoe.seekx.feature.messages.NotificationTarget
import com.coderzoe.seekx.ui.LocalImageVersions
import com.coderzoe.seekx.ui.SeekXTheme
import com.coderzoe.seekx.ui.dragCancelsTaps
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.collectIndexed
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.launch

/** 外观设置作用在系统给 app 的显示配置上：安卓 12 起用系统给单个 app 设深浅色的接口，深浅色变了时页面不重建、界面就地换颜色，状态栏图标重新按深浅色设一次；更早的系统在窗口创建时换掉配置，改动时重建页面。点系统通知打开 app 时，把通知要去的地方交给页面 */
class MainActivity : ComponentActivity() {
    private val notificationTaps = Channel<NotificationTarget>(Channel.UNLIMITED)

    override fun attachBaseContext(newBase: Context) {
        super.attachBaseContext(newBase)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) return
        val night = (newBase.applicationContext as App).forum.settings.appearance.value.configNight() ?: return
        val uiMode = (newBase.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or night
        applyOverrideConfiguration(Configuration().apply { this.uiMode = uiMode })
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // 打开时窗口用的是带标志的启动主题，页面建好前换回只有页面底色的主题
        setTheme(R.style.Theme_SeekX)
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val forum = (application as App).forum
        if (savedInstanceState == null) MessageNotifications.targetOf(intent)?.let(notificationTaps::trySend)
        lifecycleScope.launch {
            forum.settings.appearance.collectIndexed { index, appearance ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    getSystemService(UiModeManager::class.java).setApplicationNightMode(appearance.uiModeManagerMode())
                } else if (index > 0) {
                    recreate()
                }
            }
        }
        // 最外层的 Surface 给整个 app 定下底色和默认的文字颜色，没写颜色的文字和图标在深色模式下也看得清
        setContent {
            val imageVersions by forum.imageVersions.collectAsState()
            SeekXTheme {
                CompositionLocalProvider(LocalImageVersions provides imageVersions) {
                    Surface(Modifier.fillMaxSize().dragCancelsTaps()) { AppRoot(forum, (application as App).appUpdates, notificationTaps.receiveAsFlow()) }
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        MessageNotifications.targetOf(intent)?.let(notificationTaps::trySend)
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        enableEdgeToEdge()
    }
}

private fun Appearance.uiModeManagerMode() = when (this) {
    Appearance.System -> UiModeManager.MODE_NIGHT_AUTO
    Appearance.Light -> UiModeManager.MODE_NIGHT_NO
    Appearance.Dark -> UiModeManager.MODE_NIGHT_YES
}

/** 配置里的深浅色，跟着手机时为 null，不改配置 */
private fun Appearance.configNight(): Int? = when (this) {
    Appearance.System -> null
    Appearance.Light -> Configuration.UI_MODE_NIGHT_NO
    Appearance.Dark -> Configuration.UI_MODE_NIGHT_YES
}
