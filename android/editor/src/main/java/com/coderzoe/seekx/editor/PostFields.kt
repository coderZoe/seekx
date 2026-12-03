package com.coderzoe.seekx.editor

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.ReadLimit
import com.coderzoe.seekx.ui.PopupMenu
import com.coderzoe.seekx.ui.PopupMenuItem
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.hairline

private val CHIP_HEIGHT = 32.dp
private val CHIP_ICON = 16.dp
private val CHIP_ARROW = 18.dp

/** 发帖和编辑主楼的标题：正文上面一行没有边框的大字输入框，下面一道细线，键盘上的"下一项"跳到正文；focus 由编辑页决定要不要先给它 */
@Composable
fun PostTitleField(state: TextFieldState, focus: FocusRequester) {
    val scheme = MaterialTheme.colorScheme
    val style = MaterialTheme.typography.headlineSmall.copy(color = scheme.onSurface)
    BasicTextField(
        state = state,
        modifier = Modifier.fillMaxWidth().focusRequester(focus).padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 12.dp),
        textStyle = style,
        lineLimits = TextFieldLineLimits.SingleLine,
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Next),
        cursorBrush = SolidColor(scheme.primary),
        decorator = { field ->
            Box {
                if (state.text.isEmpty()) Text("请输入标题", style = style.copy(color = scheme.outline))
                field()
            }
        },
    )
    Box(Modifier.padding(horizontal = 16.dp).fillMaxWidth().height(1.dp).background(scheme.hairline))
}

/** 工具栏上方的一排选项胶囊 */
@Composable
fun PostOptionRow(content: @Composable () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) { content() }
}

/** 一枚选项胶囊：图标、现在的值、向下的箭头。unset 为 true 时还没选，整枚是主题色，提醒要选 */
@Composable
fun OptionChip(icon: Painter, text: String, unset: Boolean, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val accent = if (unset) scheme.primary else scheme.onSurfaceVariant
    Row(
        Modifier
            .heightIn(min = CHIP_HEIGHT)
            .clip(CircleShape)
            .background(scheme.surface)
            .border(1.dp, if (unset) scheme.primary else scheme.outlineVariant, CircleShape)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(start = 10.dp, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Icon(icon, contentDescription = null, tint = accent, modifier = Modifier.size(CHIP_ICON))
        Text(text, style = MaterialTheme.typography.bodyMedium, color = if (unset) scheme.primary else scheme.onSurface)
        Icon(Icons.Filled.KeyboardArrowDown, contentDescription = null, tint = accent, modifier = Modifier.size(CHIP_ARROW))
    }
}

/** 阅读限制的胶囊，发帖和编辑主楼用：点开是弹出菜单，当前那项打勾；公开时是开着的锁，有限制时是关着的锁 */
@Composable
fun ReadLimitChip(readLimit: ReadLimit?, readLimits: List<ReadLimit?>, onReadLimit: (ReadLimit?) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        val icon = if (readLimit == null) R.drawable.ic_lock_open else UiR.drawable.ic_lock
        OptionChip(painterResource(icon), NodeSeek.readLimitText(readLimit), unset = false) { open = true }
        PopupMenu(expanded = open, onDismiss = { open = false }, keepKeyboard = true) {
            readLimits.forEach { limit ->
                PopupMenuItem(NodeSeek.readLimitText(limit), checked = limit == readLimit, onClick = {
                    open = false
                    onReadLimit(limit)
                })
            }
        }
    }
}
