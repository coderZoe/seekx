package com.coderzoe.seekx.feature.messages

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.LocalActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.coderzoe.seekx.data.Settings as AppSettings

/** 手机现在让不让 app 发通知，页面每次回到前台时重新读：用户可能刚在系统的框里选了，或者去系统设置里改过 */
@Composable
internal fun rememberNotificationsAllowed(): Boolean {
    val context = LocalContext.current
    var allowed by remember { mutableStateOf(NotificationManagerCompat.from(context).areNotificationsEnabled()) }
    LifecycleResumeEffect(context) {
        allowed = NotificationManagerCompat.from(context).areNotificationsEnabled()
        onPauseOrDispose {}
    }
    return allowed
}

/**
 * 点"开启"要做的事：安卓 13 起还没问过、或者系统还肯再弹框时，弹系统问要不要允许通知的框；
 * 被拒绝到系统不再弹框，或者是用户自己在系统里关掉的（包括更早的系统），打开系统里 SeekX 的通知设置
 */
@Composable
internal fun rememberEnableNotifications(settings: AppSettings): () -> Unit {
    val context = LocalContext.current
    val activity = LocalActivity.current
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {}
    return {
        val permission = Manifest.permission.POST_NOTIFICATIONS
        val canAsk = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, permission) != PackageManager.PERMISSION_GRANTED &&
            (!settings.notificationAsked || activity != null && ActivityCompat.shouldShowRequestPermissionRationale(activity, permission))
        if (canAsk) {
            settings.markNotificationAsked()
            ask.launch(permission)
        } else {
            context.openNotificationSettings()
        }
    }
}

/** 打开系统里 SeekX 的通知设置：总开关和每一类的铃声、横幅、锁屏都在那里 */
internal fun Context.openNotificationSettings() {
    startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
}
