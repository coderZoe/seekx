package com.coderzoe.seekx.feature.account

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.TOP_BAR_HEIGHT
import com.coderzoe.seekx.ui.ToastHost

internal val CONTENT_MAX_WIDTH = 420.dp
private val SIDE_PADDING = 24.dp

/** 入场：内容一块块往上淡入，每块 0.55 秒，相隔 0.07 秒，往上滑 14 */
private const val ENTRANCE_ITEM_MS = 550
private const val ENTRANCE_STAGGER_MS = 70
private const val ENTRANCE_ITEMS = 8
private val ENTRANCE_RISE = 14.dp
private val ENTRANCE_EASING = CubicBezierEasing(0.2f, 0.7f, 0.2f, 1f)
private const val STEP_FADE_MS = 220

/** 提示跟在这一步内容的下面：胶囊自己上下留 12，再加 4，离最后一块内容 16 */
private val TOAST_GAP = 4.dp

/**
 * 登录页：首页是会动的标志、账号密码和登录，下面换邮箱、短信动态验证，最底下注册和在网页中登录；
 * 两步验证、验证邮箱、邮箱和短信登录是同一页里换着露出来的几步，返回先回到账号密码；提示跟在这一步内容的下面，不放在空着的屏幕底部。uid 是要重新登录的账号，填好它记住的账号密码，添加账号时为 null；note 是为什么来登录页，红字写在名字下面
 */
@Composable
fun LoginScreen(forum: Forum, uid: Long?, note: String?, onClose: () -> Unit) {
    val vm: LoginViewModel = viewModel { LoginViewModel(forum, uid) }
    LaunchedEffect(vm.finished) { if (vm.finished) onClose() }
    BackHandler(enabled = vm.step != LoginStep.Password) { vm.back() }
    val entrance = remember { Animatable(0f) }
    LaunchedEffect(Unit) { entrance.animateTo(1f, tween(ENTRANCE_ITEM_MS + ENTRANCE_STAGGER_MS * (ENTRANCE_ITEMS - 1), easing = LinearEasing)) }
    val stagger: Modifier.(Int) -> Modifier = { order -> entranceOf(order) { entrance.value } }

    Scaffold(containerColor = MaterialTheme.colorScheme.surface, contentWindowInsets = WindowInsets(0)) { _ ->
        BoxWithConstraints(Modifier.fillMaxSize().safeDrawingPadding().imePadding()) {
            val pageHeight = maxHeight - TOP_BAR_HEIGHT
            Column(Modifier.fillMaxSize()) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    BackButton({ if (!vm.back()) onClose() })
                    Spacer(Modifier.weight(1f))
                    if (vm.hasSaved && vm.step == LoginStep.Password) {
                        PlainIconButton(onClick = vm::forgetSaved) { Icon(Icons.Filled.Delete, contentDescription = "清除记住的账号") }
                    }
                }
                AnimatedContent(vm.step, transitionSpec = { fadeIn(tween(STEP_FADE_MS)) togetherWith fadeOut(tween(STEP_FADE_MS)) }, contentKey = { it::class }, label = "login step") { step ->
                    Column(
                        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = SIDE_PADDING),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Column(
                            Modifier.widthIn(max = CONTENT_MAX_WIDTH).fillMaxWidth().heightIn(min = pageHeight),
                            verticalArrangement = if (step == LoginStep.Password) Arrangement.SpaceBetween else Arrangement.Top,
                        ) {
                            Column(Modifier.fillMaxWidth()) {
                                when (step) {
                                    LoginStep.Password -> PasswordStep(vm, note, stagger)
                                    LoginStep.TwoFactor -> TwoFactorStep(vm)
                                    is LoginStep.Email -> EmailStep(vm, step)
                                    is LoginStep.Sms -> SmsStep(vm, step.challenge, vm.toasts::show)
                                }
                                ToastHost(vm.toasts, Modifier.padding(top = TOAST_GAP))
                            }
                            if (step == LoginStep.Password) LoginFooter(onWeb = { vm.web = it }, Modifier.padding(top = 18.dp).stagger(7))
                        }
                    }
                }
            }
        }
    }

    vm.web?.let { way ->
        LoginPage(forum = forum, way = way, uid = uid, onClose = { vm.web = null }, onLoggedIn = {
            vm.web = null
            vm.finish()
        })
    }
}

/** 第 order 块的入场：progress 是整段入场走到哪了（0 到 1） */
private fun Modifier.entranceOf(order: Int, progress: () -> Float): Modifier = graphicsLayer {
    val total = (ENTRANCE_ITEM_MS + ENTRANCE_STAGGER_MS * (ENTRANCE_ITEMS - 1)).toFloat()
    val local = ((progress() * total - order * ENTRANCE_STAGGER_MS) / ENTRANCE_ITEM_MS).coerceIn(0f, 1f)
    val eased = ENTRANCE_EASING.transform(local)
    alpha = eased
    translationY = (1f - eased) * ENTRANCE_RISE.toPx()
}
