package com.coderzoe.seekx.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicSecureTextField
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.KeyboardActionHandler
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.TextObfuscationMode
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp

/** 表单输入框的形状 */
private val FIELD_SHAPE = RoundedCornerShape(14.dp)

private val FIELD_HEIGHT = 50.dp
private val FIELD_PADDING = 14.dp
private val LEADING_ICON = 20.dp
private val LEADING_GAP = 10.dp

/** 表单里的单行输入框：浅灰实心圆角，没打字时框里是提示字；leadingIcon 是前面的小图标，trailing 是后面的按钮 */
@Composable
fun FormField(
    state: TextFieldState,
    modifier: Modifier = Modifier,
    placeholder: String? = null,
    leadingIcon: ImageVector? = null,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    trailing: @Composable () -> Unit = {},
) {
    val scheme = MaterialTheme.colorScheme
    BasicTextField(
        state = state,
        textStyle = MaterialTheme.typography.bodyLarge.copy(color = scheme.onSurface),
        lineLimits = TextFieldLineLimits.SingleLine,
        keyboardOptions = keyboardOptions,
        cursorBrush = SolidColor(scheme.primary),
        modifier = modifier.fillMaxWidth(),
        decorator = { field -> FieldFrame(placeholder.takeIf { state.text.isEmpty() }, leadingIcon, trailing, field) },
    )
}

/** 多行输入框：和 [FormField] 一个样子，至少 minLines 行高，字多了往下长；提示字可以有几行；focus 交给里面打字的地方；footer 放在框里文字下面，中间隔一道细线，比如签名的格式工具 */
@Composable
fun FormTextArea(
    state: TextFieldState,
    modifier: Modifier = Modifier,
    placeholder: String? = null,
    minLines: Int = 4,
    focus: FocusRequester? = null,
    footer: (@Composable () -> Unit)? = null,
) {
    val scheme = MaterialTheme.colorScheme
    Column(modifier.fillMaxWidth().clip(FIELD_SHAPE).background(scheme.fill)) {
        BasicTextField(
            state = state,
            textStyle = MaterialTheme.typography.bodyLarge.copy(color = scheme.onSurface),
            lineLimits = TextFieldLineLimits.MultiLine(minHeightInLines = minLines),
            cursorBrush = SolidColor(scheme.primary),
            modifier = Modifier.fillMaxWidth().then(focus?.let { Modifier.focusRequester(it) } ?: Modifier),
            decorator = { field ->
                Box(Modifier.fillMaxWidth().padding(FIELD_PADDING)) {
                    if (placeholder != null && state.text.isEmpty()) Text(placeholder, style = MaterialTheme.typography.bodyLarge, color = scheme.outline)
                    field()
                }
            },
        )
        if (footer != null) {
            HorizontalDivider(color = scheme.hairline)
            footer()
        }
    }
}

/** 密码输入框：和 [FormField] 一样，后面多一个眼睛按钮切换显示密码；藏着时刚打的那个字先露一下再藏起来；按键盘上的完成键时调 onKeyboardAction */
@Composable
fun PasswordField(
    state: TextFieldState,
    modifier: Modifier = Modifier,
    placeholder: String? = null,
    leadingIcon: ImageVector? = null,
    keyboardOptions: KeyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
    onKeyboardAction: (() -> Unit)? = null,
) {
    val scheme = MaterialTheme.colorScheme
    var shown by rememberSaveable { mutableStateOf(false) }
    BasicSecureTextField(
        state = state,
        textStyle = MaterialTheme.typography.bodyLarge.copy(color = scheme.onSurface),
        keyboardOptions = keyboardOptions,
        onKeyboardAction = onKeyboardAction?.let { action -> KeyboardActionHandler { action() } },
        textObfuscationMode = if (shown) TextObfuscationMode.Visible else TextObfuscationMode.RevealLastTyped,
        cursorBrush = SolidColor(scheme.primary),
        modifier = modifier.fillMaxWidth(),
        decorator = { field ->
            FieldFrame(placeholder.takeIf { state.text.isEmpty() }, leadingIcon, trailing = {
                PlainIconButton(onClick = { shown = !shown }) {
                    Icon(
                        painter = painterResource(if (shown) R.drawable.ic_visibility_off else R.drawable.ic_visibility),
                        contentDescription = if (shown) "隐藏密码" else "显示密码",
                        tint = scheme.onSurfaceVariant,
                    )
                }
            }, field)
        },
    )
}

/** 输入框的外框：浅灰圆角底，前面的图标、提示字或打的字、后面的按钮排成一行；字放大时跟着长高 */
@Composable
private fun FieldFrame(placeholder: String?, leadingIcon: ImageVector?, trailing: @Composable () -> Unit, field: @Composable () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier.fillMaxWidth().heightIn(min = FIELD_HEIGHT).clip(FIELD_SHAPE).background(scheme.fill).padding(start = FIELD_PADDING),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        leadingIcon?.let { Icon(it, contentDescription = null, tint = scheme.outline, modifier = Modifier.padding(end = LEADING_GAP).size(LEADING_ICON)) }
        Box(Modifier.weight(1f).padding(end = FIELD_PADDING)) {
            placeholder?.let { Text(it, style = MaterialTheme.typography.bodyLarge, color = scheme.outline, maxLines = 1) }
            field()
        }
        trailing()
    }
}

/** 像输入框的一格：浅灰圆角底，和输入框一样高、一样留白，content 横着排；onClick 不为 null 时点开去选，onClickLabel 是读屏时的名字 */
@Composable
fun FieldBox(modifier: Modifier = Modifier, onClickLabel: String? = null, onClick: (() -> Unit)? = null, content: @Composable RowScope.() -> Unit) {
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = FIELD_HEIGHT)
            .clip(FIELD_SHAPE)
            .background(MaterialTheme.colorScheme.fill)
            .then(if (onClick != null) Modifier.clickable(role = Role.Button, onClickLabel = onClickLabel, onClick = onClick) else Modifier)
            .padding(horizontal = FIELD_PADDING),
        verticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}
