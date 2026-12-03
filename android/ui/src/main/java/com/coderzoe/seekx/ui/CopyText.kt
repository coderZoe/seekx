package com.coderzoe.seekx.ui

import android.content.ClipData
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import kotlinx.coroutines.launch

/** 复制文字的操作，返回的函数的参数是剪贴板里这条内容的说明和文字本身；复制后交给 onToast 一条"已复制"，不靠系统的提示 */
@Composable
fun rememberCopyText(onToast: (Toast) -> Unit): (label: String, text: String) -> Unit {
    val clipboard = LocalClipboard.current
    val scope = rememberCoroutineScope()
    val notify by rememberUpdatedState(onToast)
    return remember(clipboard, scope) {
        { label, text ->
            scope.launch {
                clipboard.setClipEntry(ClipEntry(ClipData.newPlainText(label, text)))
                notify(Toast.done(COPIED))
            }
        }
    }
}

/** 复制以后的提示 */
private const val COPIED = "已复制"
