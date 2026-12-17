package com.coderzoe.seekx.editor

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.EditorChoices
import com.coderzoe.seekx.ui.CircleIconButton
import com.coderzoe.seekx.ui.ContentBlock
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.MetaText
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.PopupMenu
import com.coderzoe.seekx.ui.PopupMenuItem
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.isShortWindow
import com.coderzoe.seekx.ui.rememberCopyText
import com.coderzoe.seekx.ui.sheetSurface
import com.coderzoe.seekx.ui.sheetToolbar

/** 面板标题栏的高度，比页面的顶栏矮 */
private val PANEL_BAR_HEIGHT = 44.dp
private val SEND_BUTTON_SIZE = 36.dp

/** 发送圆钮前面空出的距离，加上图标按钮里图标旁边空的 10，最后一个图标到圆钮就和图标之间一样隔 20 */
private val SEND_BUTTON_GAP = 10.dp

/** 顶栏上格式、插入两个图标的大小 */
private val BAR_ICON_SIZE = 20.dp

/** 编辑面板的内容：顶栏、正文（header 在正文上面，accessory 在工具栏上方）、工具栏和表情；startFocus 是打开时光标先放在哪，canSubmit 为 false 或者还有图片没传完时发送按钮变淡、不能点 */
@Composable
internal fun EditorPanel(
    session: EditorSession,
    uploads: ImageUploads,
    choices: EditorChoices,
    keyboardArea: KeyboardArea,
    focus: FocusRequester,
    modifier: Modifier,
    handle: Modifier?,
    toolbarLift: Density.() -> Int,
    canSubmit: () -> Boolean,
    submitting: Boolean,
    onSubmit: () -> Unit,
    onClose: () -> Unit,
    onInsert: (InsertTool) -> Unit,
    toasts: ToastState,
    header: (@Composable (titleFocus: FocusRequester) -> Unit)? = null,
    accessory: (@Composable () -> Unit)? = null,
    startFocus: StartFocus = StartFocus.Content,
) {
    val titleFocus = remember { FocusRequester() }
    val formattingShown by choices.formattingShown.collectAsState()
    val toolbarExpanded by choices.toolbarExpanded.collectAsState()
    val stickerGroup by choices.stickerGroup.collectAsState()
    val keyboard = LocalSoftwareKeyboardController.current
    val focusManager = LocalFocusManager.current
    val density = LocalDensity.current
    var previewing by rememberSaveable { mutableStateOf(false) }
    var bottomHeight by remember { mutableIntStateOf(0) }
    val short = isShortWindow()
    val toolbarShown = !previewing && !short
    val bottomShown = toolbarShown || accessory != null
    val text = session.text
    val copy = rememberCopyText(toasts::show)
    val unavailable = remember(session) { InsertTool.entries.mapNotNull { tool -> tool.unavailableReason(session)?.let { tool to it } }.toMap() }

    fun showKeyboard() {
        focus.requestFocus()
        keyboard?.show()
    }

    fun toggleStickers() {
        if (keyboardArea.stickers) {
            showKeyboard()
        } else {
            keyboardArea.stickers = true
            keyboard?.hide()
        }
    }

    BackHandler {
        when {
            keyboardArea.stickers -> keyboardArea.stickers = false
            previewing -> previewing = false
            else -> onClose()
        }
    }

    Box(modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))) {
        Column(Modifier.fillMaxSize()) {
            Column(handle ?: Modifier) {
                if (handle != null) SheetGrip()
                EditorTopBar(
                    title = session.title,
                    kind = session.kind,
                    tools = if (short && !previewing) {
                        {
                            MarkdownToolStrip(
                                text = text,
                                uploads = uploads,
                                formatting = formattingShown,
                                postSyntax = session.kind.postSyntax,
                                stickersOpen = keyboardArea.stickers,
                                onStickers = if (session.kind.stickers) ::toggleStickers else null,
                            )
                        }
                    } else {
                        null
                    },
                    previewing = previewing,
                    formattingShown = formattingShown,
                    canSubmit = canSubmit() && uploads.waiting == 0,
                    submitting = submitting,
                    onClose = onClose,
                    onPreview = { show ->
                        previewing = show
                        if (show) {
                            keyboardArea.stickers = false
                            focusManager.clearFocus()
                            keyboard?.hide()
                        } else {
                            showKeyboard()
                        }
                    },
                    onToggleFormatting = choices::toggleFormatting,
                    unavailableTools = unavailable.keys,
                    onInsert = { tool ->
                        val reason = unavailable[tool]
                        if (reason != null) toasts.show(Toast.hint(reason)) else onInsert(tool)
                    },
                    onSubmit = onSubmit,
                )
            }
            if (short) ImageUploadStatus(uploads)
            Box(Modifier.weight(1f).fillMaxWidth()) {
                if (header == null) {
                    if (previewing) Preview(session, Modifier.fillMaxSize().verticalScroll(rememberScrollState())) else EditorInput(text, session.postId, focus, session.people, session.kind.placeholder, copy, Modifier.fillMaxSize())
                } else {
                    ScrollsWithHeader({ header(titleFocus) }) { bodyHeight ->
                        val body = Modifier.fillMaxWidth().heightIn(min = bodyHeight)
                        if (previewing) Preview(session, body) else EditorInput(text, session.postId, focus, session.people, session.kind.placeholder, copy, body)
                    }
                }
            }
            val reserved = (if (bottomShown) bottomHeight else 0) + keyboardArea.coveredTarget(density)
            Spacer(Modifier.height(with(density) { reserved.toDp() }))
        }
        if (keyboardArea.stickers && !previewing) {
            StickerPanel(
                group = stickerGroup,
                onGroup = choices::chooseStickerGroup,
                onPick = { text.insertSnippet(NodeSeek.stickerSnippet(it)) },
                modifier = Modifier.align(Alignment.BottomCenter).height(with(density) { keyboardArea.panelHeight.toDp() }),
            )
        }
        if (bottomShown) {
            Column(
                Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .onSizeChanged { bottomHeight = it.height }
                    .offset { IntOffset(0, -toolbarLift()) },
            ) {
                accessory?.invoke()
                if (toolbarShown) {
                    MarkdownToolbar(
                        text = text,
                        uploads = uploads,
                        formatting = formattingShown,
                        postSyntax = session.kind.postSyntax,
                        stickersOpen = keyboardArea.stickers,
                        onStickers = if (session.kind.stickers) ::toggleStickers else null,
                        expanded = toolbarExpanded,
                        onToggleExpanded = choices::toggleToolbar,
                        color = MaterialTheme.colorScheme.sheetToolbar,
                    )
                }
            }
        }
        ToastHost(toasts, Modifier.align(Alignment.BottomCenter).offset { IntOffset(0, -toolbarLift() - if (bottomShown) bottomHeight else 0) })
    }

    LaunchedEffect(session) { if (startFocus == StartFocus.Title) titleFocus.requestFocus() else focus.requestFocus() }
}

/** 顶栏右边：内容和预览、格式、插入、发送；格式显示或隐藏工具栏里的格式按钮，插入弹出投票这类不常用的工具（unavailableTools 是这次不能用的），写主页说明时没有插入、发送换成保存；tools 是窗口矮时并进顶栏的工具 */
@Composable
private fun EditorTopBar(
    title: String,
    kind: EditorKind,
    tools: (@Composable () -> Unit)?,
    previewing: Boolean,
    formattingShown: Boolean,
    canSubmit: Boolean,
    submitting: Boolean,
    onClose: () -> Unit,
    onPreview: (Boolean) -> Unit,
    onToggleFormatting: () -> Unit,
    unavailableTools: Set<InsertTool>,
    onInsert: (InsertTool) -> Unit,
    onSubmit: () -> Unit,
) {
    PageBar(title, onClose, tools, MaterialTheme.colorScheme.sheetSurface, PANEL_BAR_HEIGHT) {
        TextTab("内容", selected = !previewing) { onPreview(false) }
        TextTab("预览", selected = previewing) { onPreview(true) }
        PlainIconButton(onClick = onToggleFormatting, enabled = !previewing) {
            Icon(
                painter = painterResource(R.drawable.ic_format_size),
                contentDescription = if (formattingShown) "隐藏格式按钮" else "显示格式按钮",
                tint = if (formattingShown) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(BAR_ICON_SIZE),
            )
        }
        if (kind.postSyntax) InsertMenu(enabled = !previewing, unavailable = unavailableTools, onInsert = onInsert)
        CircleIconButton(
            icon = rememberVectorPainter(kind.submitIcon),
            contentDescription = kind.submitLabel,
            onClick = onSubmit,
            modifier = Modifier.padding(start = SEND_BUTTON_GAP).size(SEND_BUTTON_SIZE),
            enabled = canSubmit,
            busy = submitting,
        )
    }
}

/** 插入工具的菜单：点一项先关菜单再调 onInsert；unavailable 里的工具变淡，点了也调 onInsert，由它说明原因 */
@Composable
private fun InsertMenu(enabled: Boolean, unavailable: Set<InsertTool>, onInsert: (InsertTool) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        PlainIconButton(onClick = { open = true }, enabled = enabled) {
            Icon(
                painter = painterResource(R.drawable.ic_toolbar),
                contentDescription = "插入",
                tint = if (open) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(BAR_ICON_SIZE),
            )
        }
        PopupMenu(expanded = open, onDismiss = { open = false }, keepKeyboard = true) {
            InsertTool.entries.forEach { tool ->
                PopupMenuItem(tool.label, icon = painterResource(tool.icon), unavailable = tool in unavailable, onClick = {
                    open = false
                    onInsert(tool)
                })
            }
        }
    }
}

/** 标题（header）和正文一起上下滚动：正文最矮占满标题下面剩下的地方，写长了标题滚上去；body 的参数是正文最矮多高 */
@Composable
private fun ScrollsWithHeader(header: @Composable () -> Unit, body: @Composable (minHeight: Dp) -> Unit) {
    var headerHeight by remember { mutableIntStateOf(0) }
    val density = LocalDensity.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val bodyHeight = (maxHeight - with(density) { headerHeight.toDp() }).coerceAtLeast(0.dp)
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            Column(Modifier.onSizeChanged { headerHeight = it.height }) { header() }
            body(bodyHeight)
        }
    }
}

/** 预览这次编辑写的内容：按站点的 Markdown 规则显示，帖子和主页说明各按各的规则，引用本帖楼层的和帖子里一样是卡片，发出去以站点显示为准 */
@Composable
private fun Preview(session: EditorSession, modifier: Modifier) {
    val content = session.text.text.toString()
    val blocks = remember(content, session) { session.kind.preview(content, session.postId) }
    val context = remember(session) { ContentContext(uids = session.people) }
    Column(modifier.padding(16.dp)) {
        if (blocks.isEmpty()) MetaText("还没有内容")
        blocks.forEachIndexed { index, block -> ContentBlock(block, context, trimTop = index == 0, trimBottom = index == blocks.lastIndex) }
    }
}
