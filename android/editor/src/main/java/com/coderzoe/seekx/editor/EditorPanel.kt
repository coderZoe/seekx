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
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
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

/**
 * 编辑面板的内容：顶栏、正文（header 在正文上面，accessory 在工具栏上方）、工具栏和表情；窗口矮（横着拿手机）时工具栏并进顶栏，上传进度写在顶栏下面。
 * startFocus 是打开时光标先放在哪，canSubmit 为 false 或者还有图片没传完时发送按钮变淡、不能点
 */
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
    val mode = rememberPanelMode(keyboardArea, focus)
    val titleFocus = remember { FocusRequester() }
    val density = LocalDensity.current
    val short = isShortWindow()
    val toolbarShown = !mode.previewing && !short
    val bottomShown = toolbarShown || accessory != null
    var bottomHeight by remember { mutableIntStateOf(0) }

    BackHandler { if (!mode.back()) onClose() }

    Box(modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))) {
        Column(Modifier.fillMaxSize()) {
            Column(handle ?: Modifier) {
                if (handle != null) SheetGrip()
                EditorTopBar(
                    session = session,
                    uploads = uploads,
                    choices = choices,
                    mode = mode,
                    toolsInBar = short,
                    canSubmit = canSubmit() && uploads.waiting == 0,
                    submitting = submitting,
                    onClose = onClose,
                    onInsert = { tool ->
                        val reason = tool.unavailableReason(session)
                        if (reason != null) toasts.show(Toast.hint(reason)) else onInsert(tool)
                    },
                    onSubmit = onSubmit,
                )
            }
            if (short) ImageUploadStatus(uploads)
            PanelText(session, mode.previewing, focus, titleFocus, header, toasts, Modifier.weight(1f).fillMaxWidth())
            val reserved = (if (bottomShown) bottomHeight else 0) + keyboardArea.coveredTarget(density)
            Spacer(Modifier.height(with(density) { reserved.toDp() }))
        }
        if (mode.stickers && !mode.previewing) {
            val group by choices.stickerGroup.collectAsState()
            StickerPanel(
                group = group,
                onGroup = choices::chooseStickerGroup,
                onPick = { session.text.insertSnippet(NodeSeek.stickerSnippet(it)) },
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
                if (toolbarShown) PanelToolbar(session, uploads, choices, mode)
            }
        }
        ToastHost(toasts, Modifier.align(Alignment.BottomCenter).offset { IntOffset(0, -toolbarLift() - if (bottomShown) bottomHeight else 0) })
    }

    LaunchedEffect(session) { if (startFocus == StartFocus.Title) titleFocus.requestFocus() else focus.requestFocus() }
}

/** 顶栏右边：内容和预览、格式、插入、发送；格式显示或隐藏工具栏里的格式按钮，插入弹出投票这类不常用的工具，写主页说明时没有插入、发送换成保存；toolsInBar 为 true 时工具栏排成一条并进顶栏 */
@Composable
private fun EditorTopBar(
    session: EditorSession,
    uploads: ImageUploads,
    choices: EditorChoices,
    mode: PanelMode,
    toolsInBar: Boolean,
    canSubmit: Boolean,
    submitting: Boolean,
    onClose: () -> Unit,
    onInsert: (InsertTool) -> Unit,
    onSubmit: () -> Unit,
) {
    val kind = session.kind
    val formattingShown by choices.formattingShown.collectAsState()
    val strip: @Composable () -> Unit = {
        MarkdownToolStrip(
            text = session.text,
            uploads = uploads,
            formatting = formattingShown,
            postSyntax = kind.postSyntax,
            stickersOpen = mode.stickers,
            onStickers = mode.stickersToggle(kind),
        )
    }
    PageBar(session.title, onClose, strip.takeIf { toolsInBar && !mode.previewing }, MaterialTheme.colorScheme.sheetSurface, PANEL_BAR_HEIGHT) {
        TextTab("内容", selected = !mode.previewing) { mode.preview(false) }
        TextTab("预览", selected = mode.previewing) { mode.preview(true) }
        PlainIconButton(onClick = choices::toggleFormatting, enabled = !mode.previewing) {
            Icon(
                painter = painterResource(R.drawable.ic_format_size),
                contentDescription = if (formattingShown) "隐藏格式按钮" else "显示格式按钮",
                tint = if (formattingShown) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(BAR_ICON_SIZE),
            )
        }
        if (kind.postSyntax) InsertMenu(session, enabled = !mode.previewing, onInsert = onInsert)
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

/** 面板底部的工具栏 */
@Composable
private fun PanelToolbar(session: EditorSession, uploads: ImageUploads, choices: EditorChoices, mode: PanelMode) {
    val formattingShown by choices.formattingShown.collectAsState()
    val expanded by choices.toolbarExpanded.collectAsState()
    MarkdownToolbar(
        text = session.text,
        uploads = uploads,
        formatting = formattingShown,
        postSyntax = session.kind.postSyntax,
        stickersOpen = mode.stickers,
        onStickers = mode.stickersToggle(session.kind),
        expanded = expanded,
        onToggleExpanded = choices::toggleToolbar,
        color = MaterialTheme.colorScheme.sheetToolbar,
    )
}

/** 工具栏的表情按钮点了做什么，这种内容不能插表情时为 null */
private fun PanelMode.stickersToggle(kind: EditorKind): (() -> Unit)? = if (kind.stickers) ::toggleStickers else null

/** 插入工具的菜单：点一项先关菜单再调 onInsert；这次编辑里不能用的工具变淡，点了也调 onInsert，由它说明原因 */
@Composable
private fun InsertMenu(session: EditorSession, enabled: Boolean, onInsert: (InsertTool) -> Unit) {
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
                PopupMenuItem(tool.label, icon = painterResource(tool.icon), unavailable = tool.unavailableReason(session) != null, onClick = {
                    open = false
                    onInsert(tool)
                })
            }
        }
    }
}

/** 正文：输入或预览；header 不为 null 时排在正文上面、一起上下滚动 */
@Composable
private fun PanelText(
    session: EditorSession,
    previewing: Boolean,
    focus: FocusRequester,
    titleFocus: FocusRequester,
    header: (@Composable (titleFocus: FocusRequester) -> Unit)?,
    toasts: ToastState,
    modifier: Modifier,
) {
    val copy = rememberCopyText(toasts::show)
    val input: @Composable (Modifier) -> Unit = { EditorInput(session.text, session.postId, focus, session.people, session.kind.placeholder, copy, it) }
    Box(modifier) {
        if (header == null) {
            if (previewing) Preview(session, Modifier.fillMaxSize().verticalScroll(rememberScrollState())) else input(Modifier.fillMaxSize())
        } else {
            ScrollsWithHeader({ header(titleFocus) }) { bodyHeight ->
                val body = Modifier.fillMaxWidth().heightIn(min = bodyHeight)
                if (previewing) Preview(session, body) else input(body)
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
