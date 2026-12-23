package com.coderzoe.seekx.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** 有底的按钮的大小。高度是最少的高度，字放大时按钮跟着变高；不管多大，能按到的范围都至少 48×48 */
enum class ButtonSize(val height: Dp, internal val padding: Dp) {
    /** 整行宽，页面上最主要的那件事 */
    Large(50.dp, 24.dp),

    /** 一排并列的，或者放在页面中间的 */
    Medium(40.dp, 16.dp),

    /** 列表行右边和顶栏里的 */
    Small(32.dp, 14.dp),
}

/** 有底的按钮的颜色：平常的底色和字色，不能点时的底色和字色。常用的几种见 [solidButton]、[softButton]、[destructiveButton] */
@Immutable
class ButtonLook(val container: Color, val content: Color, val disabledContainer: Color, val disabledContent: Color)

private val ICON_SIZE = 16.dp
private val ICON_GAP = 4.dp
private val SPINNER_GAP = 6.dp
private val VERTICAL_PADDING = 6.dp

/** 只有字的按钮的最少高度和左右留白 */
private val PLAIN_HEIGHT = 40.dp
private val PLAIN_PADDING = 12.dp

/** 只有图标的按钮的大小，能按到的范围另外扩到 48 */
private val ICON_BUTTON_SIZE = 40.dp

/** 圆形实心按钮里的图标 */
private val CIRCLE_ICON_SIZE = 20.dp

/** 换颜色时渐变的时长 */
private const val STATE_FADE_MS = 220

/** 有底的胶囊按钮，字前面可以带一个图标：按下时整个变淡，颜色换了渐变过去；enabled 为 false 时换成不能点的颜色，busy 时图标的位置换成小转圈、点了没反应 */
@Composable
fun CapsuleButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    size: ButtonSize = ButtonSize.Medium,
    look: ButtonLook = MaterialTheme.colorScheme.softButton,
    icon: Painter? = null,
    enabled: Boolean = true,
    busy: Boolean = false,
) {
    val container by animateColorAsState(if (enabled) look.container else look.disabledContainer, tween(STATE_FADE_MS), label = "button")
    val content by animateColorAsState(if (enabled) look.content else look.disabledContent, tween(STATE_FADE_MS), label = "button")
    Row(
        modifier
            .minimumInteractiveComponentSize()
            .clip(CircleShape)
            .clickable(enabled = enabled && !busy, role = Role.Button, interactionSource = null, indication = ButtonPress, onClick = onClick)
            .drawBehind { drawRect(container) }
            .heightIn(min = size.height)
            .padding(horizontal = size.padding, vertical = VERTICAL_PADDING),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val style = if (size == ButtonSize.Large) MaterialTheme.typography.largeButton else MaterialTheme.typography.labelLarge
        Label(text, icon, busy, style, content, oneLine = true)
    }
}

/** 只有字的按钮，字前面可以带一个图标：按下时变淡，不能点时整个淡到 38%，busy 时字前面一个小转圈、点了没反应 */
@Composable
fun PlainTextButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    color: Color = MaterialTheme.colorScheme.primary,
    icon: Painter? = null,
    enabled: Boolean = true,
    busy: Boolean = false,
) {
    Row(
        modifier
            .minimumInteractiveComponentSize()
            .alpha(if (enabled) 1f else DISABLED_ALPHA)
            .clickable(enabled = enabled && !busy, role = Role.Button, interactionSource = null, indication = PlainPress, onClick = onClick)
            .heightIn(min = PLAIN_HEIGHT)
            .padding(horizontal = PLAIN_PADDING, vertical = VERTICAL_PADDING),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Label(text, icon, busy, MaterialTheme.typography.labelLarge, color, oneLine = false)
    }
}

/** 只有图标的按钮，图标用 content 自己画、颜色默认跟着外面的字色：按下时变淡，不能点时整个淡到 38% */
@Composable
fun PlainIconButton(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, content: @Composable () -> Unit) {
    Box(
        modifier
            .minimumInteractiveComponentSize()
            .size(ICON_BUTTON_SIZE)
            .alpha(if (enabled) 1f else DISABLED_ALPHA)
            .clickable(enabled = enabled, role = Role.Button, interactionSource = null, indication = PlainPress, onClick = onClick),
        contentAlignment = Alignment.Center,
        content = { content() },
    )
}

/** 只有图标的圆形实心按钮：按下时整个变淡，busy 时图标换成小转圈、点了没反应 */
@Composable
fun CircleIconButton(
    icon: Painter,
    contentDescription: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    look: ButtonLook = MaterialTheme.colorScheme.solidButton,
    enabled: Boolean = true,
    busy: Boolean = false,
) {
    val container by animateColorAsState(if (enabled) look.container else look.disabledContainer, tween(STATE_FADE_MS), label = "button")
    val content by animateColorAsState(if (enabled) look.content else look.disabledContent, tween(STATE_FADE_MS), label = "button")
    Box(
        modifier
            .minimumInteractiveComponentSize()
            .size(ICON_BUTTON_SIZE)
            .clip(CircleShape)
            .clickable(enabled = enabled && !busy, role = Role.Button, interactionSource = null, indication = ButtonPress, onClick = onClick)
            .drawBehind { drawRect(container) },
        contentAlignment = Alignment.Center,
    ) {
        CompositionLocalProvider(LocalContentColor provides content) {
            if (busy) ButtonSpinner(CIRCLE_ICON_SIZE) else Icon(icon, contentDescription, tint = content, modifier = Modifier.size(CIRCLE_ICON_SIZE))
        }
    }
}

/** 按钮上的图标和字：busy 时图标的位置换成小转圈，没有图标时转圈和字一样大、放在字前面 */
@Composable
private fun Label(text: String, icon: Painter?, busy: Boolean, style: TextStyle, color: Color, oneLine: Boolean) {
    CompositionLocalProvider(LocalContentColor provides color) {
        when {
            busy && icon != null -> {
                ButtonSpinner(ICON_SIZE)
                Spacer(Modifier.width(ICON_GAP))
            }
            busy -> {
                ButtonSpinner(with(LocalDensity.current) { style.fontSize.toDp() })
                Spacer(Modifier.width(SPINNER_GAP))
            }
            icon != null -> {
                Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(ICON_SIZE))
                Spacer(Modifier.width(ICON_GAP))
            }
        }
        Text(
            text = text,
            style = style,
            color = color,
            textAlign = TextAlign.Center,
            maxLines = if (oneLine) 1 else Int.MAX_VALUE,
            overflow = if (oneLine) TextOverflow.Ellipsis else TextOverflow.Clip,
        )
    }
}

/** 按钮在等站点回应时的小转圈，颜色跟着按钮的字。有图标的按钮把它放在图标的位置 */
@Composable
private fun ButtonSpinner(size: Dp) = ArcSpinner(size, LocalContentColor.current)
