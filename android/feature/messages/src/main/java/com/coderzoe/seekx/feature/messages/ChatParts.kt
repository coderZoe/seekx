package com.coderzoe.seekx.feature.messages

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.ChatMessage
import com.coderzoe.seekx.data.OutgoingMessage
import com.coderzoe.seekx.data.OutgoingState
import com.coderzoe.seekx.editor.ImageUploadStatus
import com.coderzoe.seekx.editor.ImageUploads
import com.coderzoe.seekx.editor.MarkdownToolbar
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.AvatarBone
import com.coderzoe.seekx.ui.Backdrop
import com.coderzoe.seekx.ui.Bone
import com.coderzoe.seekx.ui.ButtonPress
import com.coderzoe.seekx.ui.CircleIconButton
import com.coderzoe.seekx.ui.ContentBlock
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.MetaText
import com.coderzoe.seekx.ui.PENDING_ALPHA
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.dayClockTime
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.fadedText
import com.coderzoe.seekx.ui.floatingCautionTile
import com.coderzoe.seekx.ui.frosted
import com.coderzoe.seekx.ui.isShortWindow
import com.coderzoe.seekx.ui.onAccentScheme
import com.coderzoe.seekx.ui.onAccentSelectionHandle
import com.coderzoe.seekx.ui.onCautionTile
import com.coderzoe.seekx.ui.selectionColors
import java.time.Duration
import java.time.Instant

private val BUBBLE_AVATAR = 36.dp
private val AVATAR_GAP = 8.dp
private val BUBBLE_MAX_WIDTH = 280.dp
private val BUBBLE_SHAPE = RoundedCornerShape(18.dp)
private val BUBBLE_PADDING = PaddingValues(horizontal = 13.dp, vertical = 9.dp)
private val ROW_PADDING = 14.dp
private val FIELD_SHAPE = RoundedCornerShape(21.dp)
private val FIELD_MIN_HEIGHT = 42.dp
private val SEND_BUTTON = 42.dp
private val FAILED_MARK = 20.dp
private val FAILED_MARK_TOUCH = 36.dp
private val CAUTION_SHAPE = RoundedCornerShape(14.dp)

/** 对话占位里的气泡，从下往上：是不是自己发的、气泡多宽 */
private val BUBBLE_BONES = listOf(true to 120.dp, false to 200.dp, false to 150.dp, true to 220.dp, false to 170.dp, true to 90.dp, false to 230.dp)
private const val INPUT_MAX_LINES = 5
private const val SHORT_INPUT_MAX_LINES = 2

/** 对话里的一行：一条消息，outgoing 不为 null 时是我发出去、还没在对话里出现的；或者和上一条隔了一段时间，中间写一次时间 */
internal sealed interface ChatRow {
    val key: Any

    data class Message(val message: ChatMessage, val outgoing: OutgoingMessage?) : ChatRow {
        override val key: Any get() = message.id
    }

    data class Time(val label: String, val beforeId: Long) : ChatRow {
        override val key: Any get() = "time-$beforeId"
    }
}

/** 从旧到新的消息拆成对话的行：第一条上面，以及和上一条隔了 [CHAT_TIME_GAP] 以上的消息上面，写一次时间 */
internal fun chatRows(messages: List<ChatMessage>, outgoing: List<OutgoingMessage>): List<ChatRow> = buildList {
    var last: Instant? = null
    (messages.map { it to null } + outgoing.map { it.message to it }).forEach { (message, pending) ->
        val time = message.time
        if (time != null && (last == null || Duration.between(last, time) >= CHAT_TIME_GAP)) add(ChatRow.Time(dayClockTime(time), message.id))
        if (time != null) last = time
        add(ChatRow.Message(message, pending))
    }
}

/** 对话中间写的时间，小字居中 */
@Composable
internal fun ChatTime(label: String) {
    Text(
        text = label,
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.fadedText,
        textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 4.dp),
    )
}

/** 一条消息：对方的在左边、浅灰气泡，自己的在右边、主题色气泡，点头像进这个人的主页；长按复制原文。outgoing 是我发出去还没在对话里出现的这条现在怎样：正在发时淡一些、下面写"发送中"，没发出去时气泡左边一个红色感叹号、下面写原因，点感叹号调 onFailed */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun MessageBubble(
    message: ChatMessage,
    mine: Boolean,
    outgoing: OutgoingState?,
    context: ContentContext,
    onOpenSender: () -> Unit,
    onFailed: () -> Unit,
) {
    val openSender = Modifier.clickable(interactionSource = null, indication = ButtonPress, onClick = onOpenSender)
    val scheme = MaterialTheme.colorScheme
    val bubbleScheme = if (mine) scheme.onAccentScheme() else scheme
    val failed = outgoing as? OutgoingState.Failed
    Column(Modifier.fillMaxWidth().alpha(if (outgoing == OutgoingState.Sending) PENDING_ALPHA else 1f), horizontalAlignment = if (mine) Alignment.End else Alignment.Start) {
        BubbleLayout(
            mine = mine,
            avatar = { Avatar(message.senderUid, BUBBLE_AVATAR, openSender) },
            mark = failed?.let { { FailedMark(onFailed) } },
        ) {
            Surface(
                shape = BUBBLE_SHAPE,
                color = if (mine) scheme.primary else scheme.surfaceContainerHigh,
                modifier = Modifier.widthIn(max = BUBBLE_MAX_WIDTH),
            ) {
                MaterialTheme(colorScheme = bubbleScheme) {
                    CompositionLocalProvider(
                        LocalContentColor provides bubbleScheme.onSurface,
                        LocalTextSelectionColors provides bubbleScheme.selectionColors(handle = if (mine) scheme.onAccentSelectionHandle else scheme.primary),
                    ) {
                        Column(Modifier.padding(BUBBLE_PADDING)) {
                            message.blocks.forEachIndexed { index, block ->
                                ContentBlock(block, context, trimTop = index == 0, trimBottom = index == message.blocks.lastIndex)
                            }
                        }
                    }
                }
            }
        }
        val under = Modifier.padding(end = ROW_PADDING + BUBBLE_AVATAR + AVATAR_GAP)
        when {
            outgoing == OutgoingState.Sending -> MetaText("发送中", under)
            failed != null -> Text(failed.reason, style = MaterialTheme.typography.bodySmall, color = scheme.destructive, modifier = under)
        }
    }
}

/** 没发出去的那条气泡左边的红色感叹号，点了选重发或删除 */
@Composable
private fun FailedMark(onClick: () -> Unit) {
    PlainIconButton(onClick = onClick, modifier = Modifier.size(FAILED_MARK_TOUCH)) {
        Icon(painterResource(UiR.drawable.ic_error), contentDescription = "没发出去，重发或删除", tint = MaterialTheme.colorScheme.destructive, modifier = Modifier.size(FAILED_MARK))
    }
}

/** 对话还在取时的占位：几条一左一右、长短不一的气泡，从底部往上排，和真的对话一样 */
@Composable
internal fun ChatBone(modifier: Modifier) {
    val line = with(LocalDensity.current) { MaterialTheme.typography.bodyMedium.lineHeight.toDp() }
    val padding = BUBBLE_PADDING.calculateTopPadding() + BUBBLE_PADDING.calculateBottomPadding()
    Skeleton {
        LazyColumn(modifier, reverseLayout = true, userScrollEnabled = false) {
            items(BUBBLE_BONES) { (mine, width) ->
                BubbleLayout(mine = mine, avatar = { AvatarBone(BUBBLE_AVATAR) }) {
                    Bone(Modifier.size(width, line + padding), BUBBLE_SHAPE)
                }
            }
        }
    }
}

/** 一条消息的排版：对方的头像在左、气泡跟在右边，自己的气泡在右、头像在气泡右侧，mark 放在自己气泡的左边、竖着居中。气泡先给头像留出位置 */
@Composable
private fun BubbleLayout(mine: Boolean, avatar: @Composable () -> Unit, mark: (@Composable () -> Unit)? = null, bubble: @Composable () -> Unit) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = ROW_PADDING, vertical = 5.dp),
        horizontalArrangement = if (mine) Arrangement.End else Arrangement.Start,
    ) {
        if (!mine) {
            avatar()
            Spacer(Modifier.width(AVATAR_GAP))
        }
        mark?.let { Box(Modifier.align(Alignment.CenterVertically)) { it() } }
        Box(Modifier.weight(1f, fill = false)) { bubble() }
        if (mine) {
            Spacer(Modifier.width(AVATAR_GAP))
            avatar()
        }
    }
}

/** 对方等级低时的交易风险提醒，浮在消息上面，照 Telegram 的置顶消息：平常只显示第一句，点一下展开、再点收起，底色半透明、后面的消息虚化着透出来（[frosted]）；lines 是网页上的那几句，点叉号关掉 */
@Composable
internal fun RiskAlert(lines: List<String>, backdrop: Backdrop, onDismiss: () -> Unit, modifier: Modifier = Modifier) {
    val scheme = MaterialTheme.colorScheme
    var expanded by rememberSaveable { mutableStateOf(false) }
    Row(
        modifier
            .fillMaxWidth()
            .padding(horizontal = ROW_PADDING, vertical = 8.dp)
            .animateContentSize()
            .frosted(backdrop, scheme.floatingCautionTile, CAUTION_SHAPE)
            .clickable(onClickLabel = if (expanded) "收起" else "展开") { expanded = !expanded }
            .padding(start = 12.dp, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.Top,
    ) {
        CompositionLocalProvider(LocalContentColor provides scheme.onCautionTile) {
            Icon(Icons.Filled.Warning, contentDescription = null, modifier = Modifier.padding(top = 2.dp).size(16.dp))
            Spacer(Modifier.width(8.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    text = lines.first(),
                    style = MaterialTheme.typography.bodySmall,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = if (expanded) Int.MAX_VALUE else 1,
                    overflow = TextOverflow.Ellipsis,
                )
                if (expanded) Text(lines.drop(1).joinToString("\n"), style = MaterialTheme.typography.bodySmall)
                Row(Modifier.padding(top = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(if (expanded) "收起" else "展开", style = MaterialTheme.typography.bodySmall)
                    Icon(
                        if (expanded) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown,
                        contentDescription = null,
                        modifier = Modifier.size(16.dp),
                    )
                }
            }
            PlainIconButton(onClick = onDismiss, modifier = Modifier.size(36.dp)) { Icon(Icons.Filled.Close, contentDescription = "关闭提醒", modifier = Modifier.size(16.dp)) }
        }
    }
}

/** 底部的输入条：一条圆角长条，有字时右边出现发送按钮，还有图片没传完时它不能点，跟着键盘上移；markdown 开着时上方有格式工具，toolsExpanded 是展开了其余的行；窗口矮时输入框最多 [SHORT_INPUT_MAX_LINES] 行，格式工具在顶栏里 */
@Composable
internal fun ChatInput(
    draft: TextFieldState,
    uploads: ImageUploads,
    markdown: Boolean,
    toolsExpanded: Boolean,
    onToggleTools: () -> Unit,
    onSend: () -> Unit,
) {
    val short = isShortWindow()
    Surface {
        Column(Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom))) {
            if (short) ImageUploadStatus(uploads) else if (markdown) MarkdownToolbar(draft, uploads, toolsExpanded, onToggleTools)
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp),
                verticalAlignment = Alignment.Bottom,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                MessageField(draft, if (short) SHORT_INPUT_MAX_LINES else INPUT_MAX_LINES, Modifier.weight(1f))
                AnimatedVisibility(draft.text.isNotBlank(), enter = fadeIn() + scaleIn(), exit = fadeOut() + scaleOut()) {
                    SendButton(enabled = uploads.waiting == 0, onSend)
                }
            }
        }
    }
}

/** 圆角长条的输入框，没字时写"发私信…" */
@Composable
private fun MessageField(draft: TextFieldState, maxLines: Int, modifier: Modifier) {
    val scheme = MaterialTheme.colorScheme
    val style = MaterialTheme.typography.bodyLarge
    BasicTextField(
        state = draft,
        lineLimits = TextFieldLineLimits.MultiLine(maxHeightInLines = maxLines),
        textStyle = style.copy(color = scheme.onSurface),
        cursorBrush = SolidColor(scheme.primary),
        modifier = modifier,
        decorator = { field ->
            Box(
                Modifier.heightIn(min = FIELD_MIN_HEIGHT).clip(FIELD_SHAPE).background(scheme.surfaceContainerHigh).padding(horizontal = 16.dp, vertical = 10.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (draft.text.isEmpty()) Text("发私信…", style = style, color = scheme.fadedText)
                field()
            }
        },
    )
}

/** 主题色的圆形发送按钮 */
@Composable
private fun SendButton(enabled: Boolean, onSend: () -> Unit) {
    CircleIconButton(rememberVectorPainter(Icons.AutoMirrored.Filled.Send), "发送", onSend, Modifier.size(SEND_BUTTON), enabled = enabled)
}
