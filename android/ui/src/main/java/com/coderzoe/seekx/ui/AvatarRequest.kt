package com.coderzoe.seekx.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.remember
import coil3.Extras
import coil3.compose.LocalPlatformContext
import coil3.request.ImageRequest
import com.coderzoe.seekx.core.NodeSeek

/** 刷新过的图片地址和刷新了几次，app 最外层从数据层接过来 */
val LocalImageVersions = compositionLocalOf<Map<String, Int>> { emptyMap() }

/** 请求里带的刷新次数：次数变了请求就不一样，正在显示的图重新加载；不进缓存的键，刷新时存下的新图直接能用 */
private val VERSION = Extras.Key(default = 0)

/** 一个人头像的图片请求，各处显示头像都用它：头像刷新过以后，正在显示的跟着换；configure 加上各处自己的要求 */
@Composable
fun rememberAvatarRequest(uid: Long, configure: ImageRequest.Builder.() -> Unit = {}): ImageRequest {
    val url = NodeSeek.avatarUrl(uid)
    val version = LocalImageVersions.current[url] ?: 0
    val context = LocalPlatformContext.current
    return remember(context, url, version) {
        ImageRequest.Builder(context).data(url).apply { extras[VERSION] = version }.apply(configure).build()
    }
}
