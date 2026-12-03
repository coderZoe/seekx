package com.coderzoe.seekx.ui

import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp

/** 对话框里的一个按钮：destructive 用红字，enabled 为 false 时点了没反应，closes 为 false 时点了对话框留着 */
class DialogAction(val label: String, val destructive: Boolean = false, val enabled: Boolean = true, val closes: Boolean = true, val onClick: () -> Unit)

/** 提示框的宽度，照苹果 */
private val ALERT_WIDTH = 270.dp
private val ALERT_SHAPE = RoundedCornerShape(14.dp)

/** 底部操作面板最宽多宽，横屏时不撑满 */
private val SHEET_MAX_WIDTH = 420.dp
private val SHEET_SHAPE = RoundedCornerShape(14.dp)

/** 贴着底边的面板顶上的圆角 */
private val PANEL_SHAPE = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)

/** 居中的提示框，照苹果：标题、说明或自己的内容，底下一排按钮；收起了就调 onDismiss，dismissible 为 false 时点外面、按返回都不关 */
@Composable
fun Alert(
    onDismiss: () -> Unit,
    actions: List<DialogAction>,
    title: String? = null,
    message: String? = null,
    dismissible: Boolean = true,
    content: (@Composable ColumnScope.() -> Unit)? = null,
) {
    val scheme = MaterialTheme.colorScheme
    FloatingDialog(onDismiss, dismissible) { modal ->
        Column(Modifier.width(ALERT_WIDTH).clip(ALERT_SHAPE).background(scheme.dialogSurface)) {
            Column(
                Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, top = 18.dp, bottom = 16.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                title?.let { Text(it, style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth()) }
                message?.let {
                    Text(it, style = MaterialTheme.typography.compactBody, color = scheme.onSurfaceVariant, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
                }
                content?.invoke(this)
            }
            Divider()
            if (actions.size <= 2) {
                Row(Modifier.height(IntrinsicSize.Min)) {
                    actions.forEachIndexed { index, action ->
                        if (index > 0) Box(Modifier.width(1.dp).fillMaxHeight().background(scheme.hairline))
                        ActionCell(action, modal, onDismiss, Modifier.weight(1f))
                    }
                }
            } else {
                actions.forEachIndexed { index, action ->
                    if (index > 0) Divider()
                    ActionCell(action, modal, onDismiss, Modifier.fillMaxWidth())
                }
            }
        }
    }
}

/** 从底部弹出的操作面板，照苹果和微信：上面一句说明（可以没有）和要做的操作，下面单独一个"取消"；收起了就调 onDismiss */
@Composable
fun ActionSheet(title: String?, onDismiss: () -> Unit, actions: List<DialogAction>, message: String? = null) {
    val scheme = MaterialTheme.colorScheme
    val header = listOfNotNull(title, message)
    ModalLayer(onDismiss, dismissible = true, Alignment.BottomCenter, ModalMotion.sheetIn, ModalMotion.sheetOut) { modal ->
        Column(Modifier.widthIn(max = SHEET_MAX_WIDTH).fillMaxWidth().padding(horizontal = 10.dp).padding(bottom = 10.dp)) {
            Column(Modifier.clip(SHEET_SHAPE).background(scheme.dialogSurface)) {
                if (header.isNotEmpty()) {
                    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        header.forEach {
                            Text(it, style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
                        }
                    }
                }
                actions.forEachIndexed { index, action ->
                    if (index > 0 || header.isNotEmpty()) Divider()
                    ActionCell(action, modal, onDismiss, Modifier.fillMaxWidth(), tall = true)
                }
            }
            Spacer(Modifier.height(8.dp))
            Box(Modifier.clip(SHEET_SHAPE).background(scheme.dialogSurface)) {
                ActionCell(DialogAction("取消") {}, modal, onDismiss, Modifier.fillMaxWidth(), tall = true)
            }
        }
    }
}

/** 从底部升起、贴着底边的面板，放不下时上下滚动；点遮罩或按返回时 dismissible 为 true 才收起再调 onDismiss，里面要关时调 [ModalScope.dismiss] */
@Composable
fun BottomPanel(onDismiss: () -> Unit, dismissible: Boolean = true, content: @Composable ColumnScope.(ModalScope) -> Unit) {
    val top = WindowInsets.safeDrawing.only(WindowInsetsSides.Top)
    ModalLayer(onDismiss, dismissible, Alignment.BottomCenter, ModalMotion.sheetIn, ModalMotion.sheetOut, top) { modal ->
        Column(
            Modifier
                .pageWidth()
                .clip(PANEL_SHAPE)
                .background(MaterialTheme.colorScheme.dialogSurface)
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom))
                .animateContentSize()
                .verticalScroll(rememberScrollState())
                .padding(start = 20.dp, end = 20.dp, top = 22.dp, bottom = 24.dp),
        ) {
            content(modal)
        }
    }
}

/** 居中浮着的一块，卡片由 content 自己画；遮罩、进出动画、点遮罩和按返回都和提示框一样，里面要关时调 [ModalScope.dismiss] */
@Composable
fun FloatingDialog(onDismiss: () -> Unit, dismissible: Boolean = true, content: @Composable (ModalScope) -> Unit) {
    ModalLayer(onDismiss, dismissible, Alignment.Center, ModalMotion.cardIn, ModalMotion.cardOut, content = content)
}

/** 对话框和操作面板共用的一层（[Modal]）：app 自己的遮罩，内容摆在 insets 以内，点遮罩或按返回时 dismissible 为 true 才收起再调 onDismiss */
@Composable
private fun ModalLayer(
    onDismiss: () -> Unit,
    dismissible: Boolean,
    alignment: Alignment,
    enter: EnterTransition,
    exit: ExitTransition,
    insets: WindowInsets = WindowInsets.safeDrawing,
    content: @Composable (ModalScope) -> Unit,
) {
    Modal(onDismiss.takeIf { dismissible }) { modal ->
        modal.Animated {
            Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.panelScrim).clickable(interactionSource = null, indication = null) {
                if (dismissible) modal.dismiss(onDismiss)
            })
        }
        Box(Modifier.fillMaxSize().windowInsetsPadding(insets), contentAlignment = alignment) {
            modal.Animated(enter, exit) { content(modal) }
        }
    }
}

/** 对话框里的一个按钮格：整格能点，tall 是底部面板里更高的那种，点了按 [DialogAction.closes] 收起或留着 */
@Composable
private fun ActionCell(action: DialogAction, modal: ModalScope, onDismiss: () -> Unit, modifier: Modifier, tall: Boolean = false) {
    val scheme = MaterialTheme.colorScheme
    val color = when {
        !action.enabled -> scheme.disabledContent
        action.destructive -> scheme.destructive
        else -> scheme.primary
    }
    Box(
        modifier
            .heightIn(min = if (tall) 52.dp else 44.dp)
            .clickable(enabled = action.enabled) {
                if (action.closes) {
                    modal.dismiss {
                        action.onClick()
                        onDismiss()
                    }
                } else {
                    action.onClick()
                }
            }
            .padding(horizontal = 12.dp, vertical = 10.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(action.label, style = MaterialTheme.typography.bodyLarge, color = color, textAlign = TextAlign.Center)
    }
}

@Composable
private fun Divider() {
    Box(Modifier.fillMaxWidth().height(1.dp).background(MaterialTheme.colorScheme.hairline))
}
