package com.coderzoe.seekx.ui

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.platform.LocalContext
import com.coderzoe.seekx.core.LotteryDraw

/** 打开别的应用的页面，打不开时返回 false：没有应用能打开、对方不让别的应用打开、地址是系统不许交给别的应用的（file:） */
fun Context.tryStart(intent: Intent): Boolean = try {
    startActivity(intent)
    true
} catch (_: RuntimeException) {
    false
}

/** 用系统打开地址，打不开时交给 onToast 一条提示 */
fun Context.openOrToast(url: String, onToast: (Toast) -> Unit) {
    if (!tryStart(Intent(Intent.ACTION_VIEW, Uri.parse(url)))) onToast(Toast.failed("没有应用能打开这个链接"))
}

/** 把网址交给系统的分享面板 */
fun Context.shareLink(url: String) {
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, url)
    startActivity(Intent.createChooser(send, null))
}

/** 正文链接按网页的去处在 app 里打开：站内的帖子、私信、开奖、用户在 app 里打开，站外的交给系统；用户主页有 onOpenUser 时弹用户卡片，否则进主页 */
@Composable
fun rememberLinkContext(
    onOpenPost: (PostTarget) -> Unit,
    onOpenChat: (uid: Long) -> Unit,
    onOpenImage: (String) -> Unit,
    onToast: (Toast) -> Unit,
    onOpenProfile: ((uid: Long, name: String?) -> Unit)? = null,
    onOpenUser: ((uid: Long?, name: String?, anchor: CardAnchor?) -> Unit)? = null,
    onOpenLottery: (LotteryDraw) -> Unit,
): ContentContext {
    val context = LocalContext.current
    val openPost by rememberUpdatedState(onOpenPost)
    val openChat by rememberUpdatedState(onOpenChat)
    val openImage by rememberUpdatedState(onOpenImage)
    val toast by rememberUpdatedState(onToast)
    val openProfile by rememberUpdatedState(onOpenProfile)
    val openUser by rememberUpdatedState(onOpenUser)
    val openLottery by rememberUpdatedState(onOpenLottery)
    val canOpenProfile = onOpenProfile != null
    val canOpenUser = onOpenUser != null
    return remember(context, canOpenProfile, canOpenUser) {
        ContentContext(
            openPost = { openPost(it) },
            openChat = { openChat(it) },
            openLottery = { openLottery(it) },
            openProfile = if (canOpenProfile) { uid -> openProfile?.invoke(uid, null) } else null,
            openOutside = { context.openOrToast(it, toast) },
            openImage = { openImage(it) },
            toast = { toast(it) },
            openUser = if (canOpenUser) { uid, name, anchor -> openUser?.invoke(uid, name, anchor) } else null,
        )
    }
}
