package com.coderzoe.seekx.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.AnimatedVisibilityScope
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.FiniteAnimationSpec
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.Transition
import androidx.compose.animation.core.rememberTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import kotlinx.coroutines.flow.first

private const val ENTER_MS = 200
private const val EXIT_MS = 200

/** 浮着的卡片出现时从多大缩回原大小 */
private const val CARD_FROM_SCALE = 1.08f

/** 盖在页面上面、铺满屏幕的一层窗口，对话框、底部面板、看大图、用户卡片都放在它里面：出现和收起由 app 自己画（[ModalScope.Animated]），窗口自带的动画和压暗都关掉；里面要关掉时调 [ModalScope.dismiss]，先播完收起的动画再通知外面；按返回键时先收起再调 onDismiss，onDismiss 为 null 时按返回不理 */
@Composable
fun Modal(onDismiss: (() -> Unit)?, content: @Composable BoxScope.(ModalScope) -> Unit) {
    val state = remember { ModalState() }
    LaunchedEffect(state) { state.closeWhenHidden() }
    if (state.closed) return
    val back by rememberUpdatedState(onDismiss)
    Dialog(
        onDismissRequest = { back?.let(state::dismiss) },
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false, dismissOnClickOutside = false),
    ) {
        val window = (LocalView.current.parent as? DialogWindowProvider)?.window
        SideEffect {
            window?.setDimAmount(0f)
            // 0 是不要窗口动画
            window?.setWindowAnimations(0)
        }
        // 动画和里面的内容在同一次组合里建好
        val transition = rememberTransition(state.shown, label = "modal")
        val modal = remember(transition) { ModalScope(state, transition) }
        Box(Modifier.fillMaxSize().dragCancelsTaps()) {
            content(modal)
            if (state.closing) Box(Modifier.fillMaxSize().pointerInput(Unit) { awaitPointerEventScope { while (true) awaitPointerEvent().changes.forEach { it.consume() } } })
        }
    }
}

/** [Modal] 里的内容用的：跟着这一层出现和收起的动画，以及先播完收起动画再关掉 */
@Stable
class ModalScope internal constructor(private val state: ModalState, private val transition: Transition<Boolean>) {
    /** 收起这一层：先播收起的动画，播完再调 then，then 里让外面不再显示它。收起途中不再接受点按，再调也不理 */
    fun dismiss(then: () -> Unit) = state.dismiss(then)

    /** 跟着这一层出现和收起的一块内容，enter、exit 是它出现和收起的样子，所有块都收起完这一层才算收起 */
    @Composable
    fun Animated(
        enter: EnterTransition = ModalMotion.fadeIn,
        exit: ExitTransition = ModalMotion.fadeOut,
        content: @Composable AnimatedVisibilityScope.() -> Unit,
    ) {
        transition.AnimatedVisibility(visible = { it }, enter = enter, exit = exit, content = content)
    }
}

/** [Modal] 里的几种出现和收起：都是 0.2 秒，出现时先快后慢，收起时先慢后快 */
object ModalMotion {
    /** 出现时的快慢，给 [ModalScope.Animated] 里自己加的动作用 */
    fun <T> enter(): FiniteAnimationSpec<T> = tween(ENTER_MS)

    /** 淡入淡出 */
    val fadeIn: EnterTransition = fadeIn(tween(ENTER_MS))
    val fadeOut: ExitTransition = fadeOut(tween(EXIT_MS, easing = FastOutLinearInEasing))

    /** 浮着的卡片：淡入并从稍大一点缩回原大小，收起时只淡出 */
    val cardIn: EnterTransition = fadeIn + scaleIn(tween(ENTER_MS), initialScale = CARD_FROM_SCALE)
    val cardOut: ExitTransition = fadeOut

    /** 贴着底边的面板：从底下滑上来，收起时滑回去 */
    val sheetIn: EnterTransition = slideInVertically(tween(ENTER_MS)) { it }
    val sheetOut: ExitTransition = slideOutVertically(tween(EXIT_MS, easing = FastOutLinearInEasing)) { it }
}

/** 一层窗口出现、收起的进度和收起后要做的事 */
internal class ModalState {
    val shown = MutableTransitionState(false).apply { targetState = true }
    private var then by mutableStateOf<(() -> Unit)?>(null)

    /** 收起的动画播完了，窗口已经去掉 */
    var closed by mutableStateOf(false)
        private set

    val closing: Boolean get() = then != null

    fun dismiss(then: () -> Unit) {
        if (this.then != null) return
        this.then = then
        shown.targetState = false
    }

    suspend fun closeWhenHidden() {
        snapshotFlow { then != null && shown.isIdle && !shown.currentState }.first { it }
        closed = true
        then?.invoke()
    }
}
