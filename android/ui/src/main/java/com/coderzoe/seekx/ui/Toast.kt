package com.coderzoe.seekx.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.findRootCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalAccessibilityManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlin.math.roundToInt

/** 提示前面的图标：做成了是勾，没做成是感叹号，只是告诉一声的不带图标 */
internal enum class ToastKind { Done, Failed, Hint }

/** 一条提示：一句只占一行的话；undo 不为 null 时后面带"撤销"，点了调它 */
class Toast private constructor(val text: String, internal val kind: ToastKind, internal val undo: (() -> Unit)?) {
    companion object {
        fun done(text: String, undo: (() -> Unit)? = null) = Toast(text, ToastKind.Done, undo)
        fun failed(text: String) = Toast(text, ToastKind.Failed, null)
        fun hint(text: String) = Toast(text, ToastKind.Hint, null)
    }
}

/** 一个页面的提示：同一时间只显示一条，新的直接顶掉还在显示的那条，被顶掉的不能再撤销 */
@Stable
class ToastState {
    internal var current by mutableStateOf<Toast?>(null)
        private set

    fun show(toast: Toast) {
        current = toast
    }

    /** toast 还显示着 */
    fun isShowing(toast: Toast): Boolean = current === toast

    internal fun dismiss(toast: Toast) {
        if (current === toast) current = null
    }
}

@Composable
fun rememberToastState(): ToastState = remember { ToastState() }

private const val ENTER_MS = 260
private const val EXIT_MS = 200

/** 胶囊离下面挨着的东西多远：底部栏、输入栏、键盘 */
private val PILL_MARGIN = 12.dp

/** 下面只有屏幕底边（手势条或导航键）时离它多远，底下空着时不贴在最下面 */
private val EDGE_GAP = 48.dp

/** 不属于哪一页的提示（比如登录刚失效），由 app 最外层提供，显示在当前页面自己的提示位置上 */
val LocalAppToasts = staticCompositionLocalOf<ToastState?> { null }

/**
 * 放在哪里就在哪里底部居中的提示，碰到导航条或键盘时挪到它们上面：下面挨着底部栏、输入栏、键盘时离它 [PILL_MARGIN]，只挨着屏幕底边时离它 [EDGE_GAP]。
 * 过一会儿自己收起，开着读屏时留得更久。页面自己没有提示时，显示 [LocalAppToasts] 里的
 */
@Composable
fun ToastHost(state: ToastState, modifier: Modifier = Modifier) {
    val app = LocalAppToasts.current
    val owner = if (state.current == null && app?.current != null) app else state
    val toast = owner.current
    val accessibility = LocalAccessibilityManager.current
    LaunchedEffect(toast) {
        if (toast == null) return@LaunchedEffect
        val shown = if (toast.undo != null) TOAST_UNDO_MS else TOAST_MS
        delay(accessibility?.calculateRecommendedTimeoutMillis(shown, containsIcons = toast.kind != ToastKind.Hint, containsText = true, containsControls = toast.undo != null) ?: shown)
        owner.dismiss(toast)
    }
    val keyboard = WindowInsets.ime
    val navigation = WindowInsets.navigationBars
    var gap by remember { mutableIntStateOf(0) }
    Box(
        modifier
            .fillMaxWidth()
            .onGloballyPositioned { gap = it.findRootCoordinates().size.height - it.boundsInRoot().bottom.roundToInt() }
            .offset {
                val keyboardBottom = keyboard.getBottom(this)
                val navigationBottom = navigation.getBottom(this)
                val covered = (maxOf(keyboardBottom, navigationBottom) - gap).coerceAtLeast(0)
                val atEdge = keyboardBottom <= navigationBottom && gap <= navigationBottom
                IntOffset(0, -(covered + if (atEdge) (EDGE_GAP - PILL_MARGIN).roundToPx() else 0))
            },
        contentAlignment = Alignment.BottomCenter,
    ) {
        AnimatedContent(
            targetState = toast,
            contentAlignment = Alignment.BottomCenter,
            transitionSpec = {
                (fadeIn(tween(ENTER_MS)) + slideInVertically(tween(ENTER_MS)) { it / 2 }) togetherWith
                    (fadeOut(tween(EXIT_MS)) + slideOutVertically(tween(EXIT_MS)) { it / 2 }) using SizeTransform(clip = false)
            },
        ) { shown ->
            if (shown != null) {
                ToastPill(shown) {
                    shown.undo?.invoke()
                    owner.dismiss(shown)
                }
            }
        }
    }
}

/** 胶囊本身：图标、一行字、"撤销"。宽度按内容来，最宽到屏幕边，字太长时省略，"撤销"始终留着；"撤销"能点的地方是胶囊的整个高度 */
@Composable
private fun ToastPill(toast: Toast, onUndo: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier
            .padding(horizontal = 24.dp, vertical = PILL_MARGIN)
            .shadow(6.dp, CircleShape)
            .background(scheme.toastSurface, CircleShape)
            .padding(start = 16.dp, end = if (toast.undo != null) 6.dp else 16.dp)
            .semantics { liveRegion = LiveRegionMode.Polite },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        CompositionLocalProvider(LocalContentColor provides scheme.onToast) { ToastContent(toast, onUndo) }
    }
}

/** 胶囊里面：图标、一行字、"撤销" */
@Composable
private fun RowScope.ToastContent(toast: Toast, onUndo: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    when (toast.kind) {
        ToastKind.Done -> Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = scheme.toastDone, modifier = Modifier.size(18.dp))
        ToastKind.Failed -> Icon(painterResource(R.drawable.ic_error), contentDescription = null, tint = scheme.toastFailed, modifier = Modifier.size(18.dp))
        ToastKind.Hint -> Unit
    }
    Text(
        text = toast.text,
        style = MaterialTheme.typography.bodyMedium,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        modifier = Modifier.weight(1f, fill = false).padding(vertical = 10.dp),
    )
    if (toast.undo != null) {
        Text(
            text = "撤销",
            style = MaterialTheme.typography.labelLarge,
            fontWeight = FontWeight.SemiBold,
            color = scheme.toastAction,
            modifier = Modifier.clip(CircleShape).clickable(onClick = onUndo).padding(horizontal = 10.dp, vertical = 10.dp),
        )
    }
}
