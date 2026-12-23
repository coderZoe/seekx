package com.coderzoe.seekx.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.platform.LocalContext
import com.coderzoe.seekx.core.LotteryDraw
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.ReceiveCode
import com.coderzoe.seekx.core.SiteLink

/** 正文内容能做的事：打开链接、楼层、图片和用户卡片，给出提示，画投票和收款码；不提供的点了没反应，openUser 不提供时头像和 @ 不能点 */
data class ContentContext(
    val openFloor: (floor: Int) -> Unit = {},
    val openPost: (PostTarget) -> Unit = {},
    val openChat: (uid: Long) -> Unit = {},
    val openLottery: (LotteryDraw) -> Unit = {},
    val openProfile: ((uid: Long) -> Unit)? = null,
    val openOutside: (url: String) -> Unit = {},
    val openImage: (url: String) -> Unit = {},
    val toast: (Toast) -> Unit = {},
    val uids: Map<String, Long> = emptyMap(),
    val imageSizes: ImageSizes = ImageSizes(),
    val vote: (@Composable (id: Long) -> Unit)? = null,
    val receive: (@Composable (code: ReceiveCode) -> Unit)? = null,
    val openUser: ((uid: Long?, name: String?, anchor: CardAnchor?) -> Unit)? = null,
) {
    /** 点了正文里的链接，anchor 是被点的那一块 */
    fun openLink(url: String, anchor: CardAnchor?) {
        when (val link = NodeSeek.siteLink(url)) {
            is SiteLink.Post -> openPost(PostTarget(link.postId, floor = link.floor))
            is SiteLink.Chat -> openChat(link.uid)
            is SiteLink.Lottery -> openLottery(link.draw)
            is SiteLink.Member -> when {
                openUser != null -> openUser.invoke(link.uid, null, anchor)
                openProfile != null -> openProfile.invoke(link.uid)
                else -> openOutside(url)
            }
            is SiteLink.Outside -> openOutside(url)
        }
    }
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
