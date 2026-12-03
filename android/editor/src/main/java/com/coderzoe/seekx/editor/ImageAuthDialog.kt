package com.coderzoe.seekx.editor

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.ProgressNote
import com.coderzoe.seekx.ui.destructive

/** 上传或管理图片前的授权确认：用户点授权后在后台完成，成功了就自己收起（onClose）再接着做 onAuthorized；授权中不能关掉，说明放不下时可以上下滚动 */
@Composable
fun ImageAuthDialog(auth: ImageHostAuth, onClose: () -> Unit, onAuthorized: () -> Unit = {}) {
    val successesBefore = rememberSaveable { auth.successes }
    val close by rememberUpdatedState(onClose)
    val proceed by rememberUpdatedState(onAuthorized)
    LaunchedEffect(auth.successes) {
        if (auth.successes == successesBefore) return@LaunchedEffect
        close()
        proceed()
    }
    val error = auth.error
    Alert(
        onDismiss = onClose,
        dismissible = !auth.authorizing,
        title = "授权 NodeImage 图床",
        message = "当前账号授权一次，之后上传和管理图片都不用再授权。",
        actions = listOf(
            DialogAction("取消", enabled = !auth.authorizing) {},
            DialogAction(if (error != null) "重试" else "授权", enabled = !auth.authorizing, closes = false) { auth.authorize() },
        ),
    ) {
        when {
            auth.authorizing -> ProgressNote("正在授权…", Modifier.align(Alignment.CenterHorizontally))
            error != null -> Text(error, color = MaterialTheme.colorScheme.destructive, style = MaterialTheme.typography.bodySmall, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
        }
    }
}
