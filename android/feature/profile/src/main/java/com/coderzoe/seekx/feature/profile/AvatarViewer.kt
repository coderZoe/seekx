package com.coderzoe.seekx.feature.profile

import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import coil3.compose.AsyncImage
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.ui.ImageSaveMenu
import com.coderzoe.seekx.ui.ViewerDialog
import com.coderzoe.seekx.ui.rememberAvatarRequest
import com.coderzoe.seekx.ui.rememberHaptics

/** 大头像占屏幕短边的比例：站点上传的头像只存了 100×100，放得太大会糊 */
private const val VIEW_FRACTION = 0.5f

/** 看一个人的大头像：深色底上居中一张方图，最大占屏幕短边的一半，不能缩放；点任意处或返回关闭，长按弹出保存 */
@Composable
internal fun AvatarViewer(uid: Long, onDismiss: () -> Unit) {
    val url = NodeSeek.avatarUrl(uid)
    var menu by remember { mutableStateOf<String?>(null) }
    val haptics = rememberHaptics()
    ViewerDialog(onDismiss) { close ->
        BoxWithConstraints(
            Modifier.fillMaxSize().pointerInput(url) {
                detectTapGestures(
                    onTap = { close() },
                    onLongPress = {
                        haptics.longPress()
                        menu = url
                    },
                )
            },
            contentAlignment = Alignment.Center,
        ) {
            AsyncImage(
                model = rememberAvatarRequest(uid),
                contentDescription = "头像",
                contentScale = ContentScale.Fit,
                modifier = Modifier.size(minOf(maxWidth, maxHeight) * VIEW_FRACTION),
            )
        }
        ImageSaveMenu(menu, onClose = { menu = null }, Modifier.align(Alignment.BottomCenter))
    }
}
