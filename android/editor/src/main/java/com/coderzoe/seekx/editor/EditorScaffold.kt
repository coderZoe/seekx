package com.coderzoe.seekx.editor

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Check
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.SoftwareKeyboardController
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Block
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.ui.RisingLayer
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState

/** 一次编辑：标题、输入的文字、写在哪个帖子里（发新帖时为 null）、名字对应的 uid（回复和引用的头像用）、写的哪种内容 */
class EditorSession(
    val title: String,
    val text: TextFieldState,
    val postId: Long?,
    val people: Map<String, Long> = emptyMap(),
    val kind: EditorKind = EditorKind.Post,
)

/** 写的是哪种内容：placeholder 是没写字时框里的提示（网页输入框里的原话），postSyntax 是有没有提示块、折叠和插入工具，stickers 是工具栏有没有表情，submitLabel、submitIcon 是提交按钮，preview 是预览按哪套 Markdown 规则，参数是写的文字和写在哪个帖子里 */
enum class EditorKind(
    val placeholder: String,
    internal val postSyntax: Boolean,
    internal val stickers: Boolean,
    internal val submitLabel: String,
    internal val submitIcon: ImageVector,
    internal val preview: (markdown: String, postId: Long?) -> List<Block>,
) {
    /** 帖子和回复 */
    Post("鼓励友善发言，禁止人身攻击", true, true, "发送", Icons.AutoMirrored.Filled.Send, NodeSeek::previewBlocks),

    /** 用户主页的说明，和网页一样是不带插件的 Markdown；工具栏和私信一样，没有表情 */
    Readme("用户主页中显示；\n支持markdown", false, false, "保存", Icons.Filled.Check, { markdown, _ -> NodeSeek.readmeBlocks(markdown) }),
}

/** 打开编辑页时光标先放在哪：标题，或者正文末尾 */
enum class StartFocus { Title, Content }

/**
 * 页面加上从底部升起的 Markdown 编辑面板，session 为 null 时收起：面板停在半屏或整页，拖顶上的短横或标题栏换档，半屏往下拖到底收起并调 onClose；page 是页面本身，参数是面板盖住页面底部多高；
 * 页面的 toasts 由这里显示，面板收起时排在页面底部浮着的控件（离导航条 floating 高）上面；插入工具是盖满整屏的另一页（[InsertPage]）
 */
@Composable
fun EditorScaffold(
    session: EditorSession?,
    tools: EditorTools,
    submitting: Boolean,
    onSubmit: () -> Unit,
    onClose: () -> Unit,
    toasts: ToastState,
    floating: Dp = 0.dp,
    page: @Composable (covered: Dp) -> Unit,
) {
    val position = remember { SheetPosition() }
    var shown by remember { mutableStateOf(session) }
    SideEffect { if (session != null) shown = session }
    val keyboard = LocalSoftwareKeyboardController.current
    val density = LocalDensity.current
    Box(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().hidesKeyboardOnTouch(session != null, keyboard)) {
            page(with(density) { position.covered.toDp() })
        }
        val panel = session ?: shown
        if (panel == null) {
            ToastHost(toasts, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = floating))
        } else {
            EditorLayer(panel, open = session != null, position, tools, submitting, onSubmit, onClose, toasts, onGone = { shown = null })
        }
    }
}

/** 一次打开的编辑面板：从底部升起的面板，和它打开的插入工具生成页。面板收起后整个离开，表情面板、预览这些状态跟着清掉 */
@Composable
private fun EditorLayer(
    session: EditorSession,
    open: Boolean,
    position: SheetPosition,
    tools: EditorTools,
    submitting: Boolean,
    onSubmit: () -> Unit,
    onClose: () -> Unit,
    toasts: ToastState,
    onGone: () -> Unit,
) {
    EditorFrame(session, open, tools) { keyboardArea, focus, onInsert ->
        EditorSheet(position, keyboardArea, open, onDismiss = onClose, onGone = onGone) { handle ->
            EditorPanel(
                session = session,
                uploads = tools.uploads,
                choices = tools.choices,
                keyboardArea = keyboardArea,
                focus = focus,
                modifier = Modifier.fillMaxSize(),
                handle = handle,
                toolbarLift = { position.toolbarLift(keyboardArea.coveredNow(this), keyboardArea.coveredTarget(this)) },
                canSubmit = { session.text.text.isNotBlank() },
                submitting = submitting,
                onSubmit = onSubmit,
                onClose = onClose,
                onInsert = onInsert,
                toasts = toasts,
            )
        }
    }
}

/** 编辑面板（或整页）和插入工具的生成页：panel 画编辑的那一层，参数是键盘区、正文的焦点和打开某个插入工具；open 变成 false 时马上结束输入、收起键盘，键盘和面板一起落下 */
@Composable
internal fun EditorFrame(
    session: EditorSession,
    open: Boolean,
    tools: EditorTools,
    panel: @Composable (keyboardArea: KeyboardArea, focus: FocusRequester, onInsert: (InsertTool) -> Unit) -> Unit,
) {
    val keyboardArea = rememberKeyboardArea()
    val focus = remember { FocusRequester() }
    val keyboard = LocalSoftwareKeyboardController.current
    val focusManager = LocalFocusManager.current
    LaunchedEffect(open) {
        if (!open) {
            focusManager.clearFocus(force = true)
            keyboard?.hide()
        }
    }
    var inserting by rememberSaveable { mutableStateOf<InsertTool?>(null) }
    panel(keyboardArea, focus) { tool ->
        keyboardArea.stickers = false
        inserting = tool
    }
    val backToText: () -> Unit = {
        inserting = null
        focus.requestFocus()
        keyboard?.show()
    }
    RisingLayer(inserting) { it.Page(session, tools, backToText) }
}

/** 面板开着时，手指一碰到页面就收起键盘；碰到的操作照常进行 */
private fun Modifier.hidesKeyboardOnTouch(enabled: Boolean, keyboard: SoftwareKeyboardController?): Modifier =
    if (!enabled) {
        this
    } else {
        pointerInput(keyboard) {
            awaitEachGesture {
                awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                keyboard?.hide()
            }
        }
    }
