package com.coderzoe.seekx.editor

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.DrawableRes
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.AlertFold
import com.coderzoe.seekx.core.AlertKind
import com.coderzoe.seekx.core.Format
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.ui.ActionSheet
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.PopupMenu
import com.coderzoe.seekx.ui.PopupMenuGap
import com.coderzoe.seekx.ui.PopupMenuItem
import com.coderzoe.seekx.ui.ProgressNote
import com.coderzoe.seekx.ui.alertAccent
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.icon

private const val COLUMNS = 9
private val ICON_SIZE = 20.dp
private val BUTTON_SIZE = 40.dp
private val FADE_WIDTH = 24.dp

/** 工具栏上一个按钮。menu 不为 null 时点了在按钮旁弹出这个菜单，菜单里的项调 close 关掉它 */
private class Tool(
    @DrawableRes val icon: Int,
    val label: String,
    val enabled: Boolean = true,
    val active: Boolean = false,
    val menu: (@Composable ColumnScope.(close: () -> Unit) -> Unit)? = null,
    val onClick: () -> Unit = {},
)

/** Markdown 工具栏，放在键盘上方，按钮和网页编辑器一样，每行 [COLUMNS] 格，第一行最后一格展开其余的行：formatting 为 false 时只留表情、图片；onStickers 为 null 时没有表情按钮；postSyntax 为 true 时多提示块和折叠；expanded 是展开了其余的行，color 是工具栏的底 */
@Composable
fun MarkdownToolbar(
    text: TextFieldState,
    uploads: ImageUploads,
    expanded: Boolean,
    onToggleExpanded: () -> Unit,
    modifier: Modifier = Modifier,
    formatting: Boolean = true,
    postSyntax: Boolean = false,
    stickersOpen: Boolean = false,
    onStickers: (() -> Unit)? = null,
    color: Color = MaterialTheme.colorScheme.surfaceContainerLow,
) {
    MarkdownTools(text, uploads, postSyntax, stickersOpen, onStickers) { inserts, formats ->
        Surface(modifier.fillMaxWidth(), color = color) {
            Column {
                HorizontalDivider(color = MaterialTheme.colorScheme.hairline)
                ImageUploadStatus(uploads)
                if (!formatting) {
                    ToolRow(inserts)
                } else {
                    val tools = inserts + formats
                    ToolRow(tools.take(COLUMNS - 1)) {
                        PlainIconButton(onClick = onToggleExpanded, modifier = Modifier.size(BUTTON_SIZE)) {
                            Icon(
                                painter = painterResource(R.drawable.ic_expand_more),
                                contentDescription = if (expanded) "收起更多工具" else "更多工具",
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.size(ICON_SIZE).rotate(if (expanded) 180f else 0f),
                            )
                        }
                    }
                    if (expanded) tools.drop(COLUMNS - 1).chunked(COLUMNS).forEach { ToolRow(it) }
                }
            }
        }
    }
}

/** 排成一条的 Markdown 工具，窗口矮时放进顶栏：按钮和 [MarkdownToolbar] 一样，放不下时左右滑动，还能滑的那一边渐渐淡出；上传进度由页面放一个 [ImageUploadStatus] 显示 */
@Composable
fun MarkdownToolStrip(
    text: TextFieldState,
    uploads: ImageUploads,
    modifier: Modifier = Modifier,
    formatting: Boolean = true,
    postSyntax: Boolean = false,
    stickersOpen: Boolean = false,
    onStickers: (() -> Unit)? = null,
) {
    MarkdownTools(text, uploads, postSyntax, stickersOpen, onStickers) { inserts, formats ->
        val scroll = rememberScrollState()
        Row(modifier.fadingEdges(scroll).horizontalScroll(scroll), verticalAlignment = Alignment.CenterVertically) {
            (if (formatting) inserts + formats else inserts).forEach { ToolButton(it) }
        }
    }
}

/**
 * 签名这种只显示成一行的地方用的格式工具，排成一条：加粗、斜体、删除线、链接、私信、行内代码、撤销、重做；没有图片、引用、标题这些一行里用不上的。
 * chatTo 不为 null 时有"私信"，插入和这个人私信的链接（[NodeSeek.chatLinkMarkdown]），签名里写自己的
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun InlineToolStrip(text: TextFieldState, modifier: Modifier = Modifier, chatTo: Long? = null) {
    val tools = listOfNotNull(
        Tool(R.drawable.ic_format_bold, "加粗") { text.applyFormat(Format.Bold) },
        Tool(R.drawable.ic_format_italic, "斜体") { text.applyFormat(Format.Italic) },
        Tool(R.drawable.ic_format_strike, "删除线") { text.applyFormat(Format.Strike) },
        Tool(R.drawable.ic_format_link, "链接") { text.applyFormat(Format.Link) },
        chatTo?.let { uid -> Tool(R.drawable.ic_format_message, "私信") { text.insertSnippet(NodeSeek.chatLinkMarkdown(uid)) } },
        Tool(R.drawable.ic_format_code, "代码") { text.applyFormat(Format.InlineCode) },
        Tool(R.drawable.ic_undo, "撤销", enabled = text.undoState.canUndo) { text.undoState.undo() },
        Tool(R.drawable.ic_redo, "重做", enabled = text.undoState.canRedo) { text.undoState.redo() },
    )
    Row(modifier, verticalAlignment = Alignment.CenterVertically) { tools.forEach { ToolButton(it) } }
}

/** 正在上传图片或上传失败时的一行说明，没有时不占地方 */
@Composable
fun ImageUploadStatus(uploads: ImageUploads, modifier: Modifier = Modifier) {
    val error = uploads.error
    if (uploads.waiting == 0 && error == null) return
    Row(modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        if (uploads.waiting > 0) {
            ProgressNote("正在上传 ${uploads.waiting} 张图片…", Modifier.weight(1f))
        } else if (error != null) {
            Text(error, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.destructive, modifier = Modifier.weight(1f))
            PlainTextButton("知道了", uploads::dismissError)
        }
    }
}

/** 两种工具栏共用的按钮和对话框：inserts 是表情、图片，formats 是格式按钮；图片按钮从系统相册选图上传，当前账号还没授权时先确认授权；清空先确认；postSyntax 时最后多提示块和折叠 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun MarkdownTools(
    text: TextFieldState,
    uploads: ImageUploads,
    postSyntax: Boolean,
    stickersOpen: Boolean,
    onStickers: (() -> Unit)?,
    content: @Composable (inserts: List<Tool>, formats: List<Tool>) -> Unit,
) {
    var askingAuthorization by rememberSaveable { mutableStateOf(false) }
    var confirmingClear by remember { mutableStateOf(false) }
    var alertFold by rememberSaveable { mutableStateOf(AlertFold.Fixed) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(MAX_IMAGES)) { uris ->
        uploads.upload(text, uris)
    }
    fun pickImages() = picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
    val authorized by uploads.authorization.authorized.collectAsState()

    val inserts = listOfNotNull(
        onStickers?.let { Tool(R.drawable.ic_sticker, "表情", active = stickersOpen, onClick = it) },
        Tool(R.drawable.ic_format_image, "图片") { if (authorized) pickImages() else askingAuthorization = true },
    )
    val formats = listOf(
        Tool(R.drawable.ic_format_bold, "加粗") { text.applyFormat(Format.Bold) },
        Tool(R.drawable.ic_format_italic, "斜体") { text.applyFormat(Format.Italic) },
        Tool(R.drawable.ic_format_heading, "标题") { text.applyFormat(Format.Heading) },
        Tool(R.drawable.ic_format_link, "链接") { text.applyFormat(Format.Link) },
        Tool(R.drawable.ic_format_quote, "引用") { text.applyFormat(Format.Quote) },
        Tool(R.drawable.ic_format_code, "代码块") { text.applyFormat(Format.Code) },
        Tool(R.drawable.ic_format_strike, "删除线") { text.applyFormat(Format.Strike) },
        Tool(R.drawable.ic_format_bullets, "无序列表") { text.applyFormat(Format.Bullets) },
        Tool(R.drawable.ic_format_numbers, "有序列表") { text.applyFormat(Format.Numbers) },
        Tool(R.drawable.ic_format_table, "表格") { text.applyFormat(Format.Table) },
        Tool(R.drawable.ic_format_divider, "分割线") { text.applyFormat(Format.Divider) },
        Tool(R.drawable.ic_undo, "撤销", enabled = text.undoState.canUndo) { text.undoState.undo() },
        Tool(R.drawable.ic_redo, "重做", enabled = text.undoState.canRedo) { text.undoState.redo() },
        Tool(R.drawable.ic_clear, "清空") { confirmingClear = true },
    ) + if (!postSyntax) emptyList() else listOf(
        Tool(R.drawable.ic_format_alert, "提示块", menu = { close ->
            AlertMenu(alertFold, onFold = { alertFold = it }) { kind ->
                close()
                text.insertAlert(kind, alertFold)
            }
        }),
        Tool(R.drawable.ic_format_fold, "折叠块和标签页", menu = { close ->
            PopupMenuItem("折叠块", onClick = { close(); text.applyFormat(Format.Details) })
            PopupMenuItem("标签页", onClick = { close(); text.applyFormat(Format.Tabs) })
        }),
    )

    content(inserts, formats)

    if (askingAuthorization) ImageAuthDialog(uploads.authorization, onClose = { askingAuthorization = false }, onAuthorized = { pickImages() })
    if (confirmingClear) {
        ActionSheet(
            title = "清空输入框里的全部内容？",
            onDismiss = { confirmingClear = false },
            actions = listOf(DialogAction("清空", destructive = true) { text.clearText() }),
        )
    }
}

/** 横向滑动的一行，还能往哪边滑，那一边的 [FADE_WIDTH] 就渐渐淡出 */
private fun Modifier.fadingEdges(scroll: ScrollState): Modifier =
    graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen).drawWithContent {
        drawContent()
        val edge = FADE_WIDTH.toPx()
        if (scroll.canScrollBackward) {
            drawRect(Brush.horizontalGradient(listOf(Color.Transparent, Color.Black), endX = edge), size = Size(edge, size.height), blendMode = BlendMode.DstIn)
        }
        if (scroll.canScrollForward) {
            drawRect(
                brush = Brush.horizontalGradient(listOf(Color.Black, Color.Transparent), startX = size.width - edge, endX = size.width),
                topLeft = Offset(size.width - edge, 0f),
                size = Size(edge, size.height),
                blendMode = BlendMode.DstIn,
            )
        }
    }

/** 一行 [COLUMNS] 格，按钮从左往右放，trailing 占最后一格，各行的按钮上下对齐 */
@Composable
private fun ToolRow(tools: List<Tool>, trailing: (@Composable () -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp)) {
        tools.forEach { tool -> Cell { ToolButton(tool) } }
        repeat(COLUMNS - tools.size - if (trailing != null) 1 else 0) { Spacer(Modifier.weight(1f)) }
        if (trailing != null) Cell(trailing)
    }
}

@Composable
private fun RowScope.Cell(content: @Composable () -> Unit) {
    Box(Modifier.weight(1f), contentAlignment = Alignment.Center) { content() }
}

@Composable
private fun ToolButton(tool: Tool) {
    var menuOpen by remember { mutableStateOf(false) }
    Box {
        PlainIconButton(onClick = { if (tool.menu != null) menuOpen = true else tool.onClick() }, enabled = tool.enabled, modifier = Modifier.size(BUTTON_SIZE)) {
            Icon(
                painter = painterResource(tool.icon),
                contentDescription = tool.label,
                tint = if (tool.active || menuOpen) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(ICON_SIZE),
            )
        }
        tool.menu?.let { menu ->
            PopupMenu(expanded = menuOpen, onDismiss = { menuOpen = false }, keepKeyboard = true) { menu { menuOpen = false } }
        }
    }
}

/** 插入提示块的菜单：上面五种类型，点一种插入；下面一组是折叠方式，带勾的是现在的，点了换勾、菜单不关 */
@Composable
private fun ColumnScope.AlertMenu(fold: AlertFold, onFold: (AlertFold) -> Unit, onInsert: (AlertKind) -> Unit) {
    val scheme = MaterialTheme.colorScheme
    AlertKind.entries.forEach { kind ->
        PopupMenuItem(kind.label, onClick = { onInsert(kind) }, icon = painterResource(kind.icon), iconTint = scheme.alertAccent(kind))
    }
    PopupMenuGap()
    AlertFold.entries.forEach { option -> PopupMenuItem(option.label, onClick = { onFold(option) }, checked = option == fold) }
}

private val AlertKind.label: String
    get() = when (this) {
        AlertKind.Note -> "笔记"
        AlertKind.Tip -> "提示"
        AlertKind.Important -> "重要"
        AlertKind.Warning -> "警告"
        AlertKind.Caution -> "注意"
    }

private val AlertFold.label: String
    get() = when (this) {
        AlertFold.Fixed -> "不折叠"
        AlertFold.Open -> "可折叠，默认展开"
        AlertFold.Closed -> "可折叠，默认收起"
    }
