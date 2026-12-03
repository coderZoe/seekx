package com.coderzoe.seekx.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp

private val ROW_HEIGHT = 52.dp
private val ROW_PADDING = PaddingValues(horizontal = 16.dp, vertical = 9.dp)
private val ROW_START = 16.dp
private val ICON_SIZE = 30.dp
private val ICON_GAP = 14.dp
private val TILE_SHAPE = RoundedCornerShape(8.dp)
private val TILE_GLYPH = 19.dp
private val LINE_GLYPH = 24.dp

/** 标题和右边的内容之间至少留多宽 */
private val TRAILING_GAP = 12.dp

/** 右边的内容换到下一行时和标题隔多远 */
private val WRAP_GAP = 6.dp

/** 正常字号下值最宽多少，剩下的留给标题；字号调大时乘上字号的倍数，和字一起变大 */
private val VALUE_MAX_WIDTH = 200.dp

/** 设置行前面的彩色图标块：白色图标放在 accent 色的圆角方块上 */
@Composable
fun TileIcon(icon: Painter, accent: Color) {
    Box(Modifier.size(ICON_SIZE).clip(TILE_SHAPE).background(accent), contentAlignment = Alignment.Center) {
        Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.onAccent, modifier = Modifier.size(TILE_GLYPH))
    }
}

/** 设置行前面的线条图标，和标题一个颜色，占的宽度和 [TileIcon] 一样 */
@Composable
fun LineIcon(icon: Painter) {
    Box(Modifier.size(ICON_SIZE), contentAlignment = Alignment.Center) {
        Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.onSurface, modifier = Modifier.size(LINE_GLYPH))
    }
}

/** 设置卡里的一行：前面可以有图标（[TileIcon]、[LineIcon]），标题下面可以有灰色的说明（warning 为 true 时是红字），右边是 trailing；标题和 trailing 排不进一行时 trailing 换到下一行靠右 */
@Composable
fun SettingRow(
    title: String,
    modifier: Modifier = Modifier,
    icon: (@Composable () -> Unit)? = null,
    subtitle: String? = null,
    warning: Boolean = false,
    trailing: @Composable RowScope.() -> Unit,
) {
    SplitRow(
        modifier.settingFocus(title).fillMaxWidth().heightIn(min = ROW_HEIGHT).padding(ROW_PADDING),
        gap = TRAILING_GAP,
        lineGap = WRAP_GAP,
        leading = { RowTitle(title, icon, subtitle, warning = warning) },
        trailing = { Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp), content = trailing) },
    )
}

/** 显示一项的值的一行：右边是值（一行，最宽 [VALUE_MAX_WIDTH]，太长省略；null 时不写），和标题排不进一行时换到下一行；onClick 不为 null 时整行能点，最右边有箭头 */
@Composable
fun ValueRow(title: String, value: String?, modifier: Modifier = Modifier, icon: (@Composable () -> Unit)? = null, onClick: (() -> Unit)? = null) {
    val scheme = MaterialTheme.colorScheme
    SettingRow(title, if (onClick != null) modifier.clickable(onClick = onClick) else modifier, icon) {
        value?.let {
            Text(
                it,
                style = MaterialTheme.typography.bodyMedium,
                color = scheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.widthIn(max = VALUE_MAX_WIDTH * LocalDensity.current.fontScale),
            )
        }
        if (onClick != null) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = scheme.outline)
    }
}

/** 带开关的一行，整行都能点；标题下面可以有一行灰色的说明 */
@Composable
fun SwitchRow(
    title: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    icon: (@Composable () -> Unit)? = null,
    subtitle: String? = null,
) {
    ToggleRow(checked, onCheckedChange, modifier.settingFocus(title).fillMaxWidth().heightIn(min = ROW_HEIGHT), ROW_PADDING) {
        RowTitle(title, icon, subtitle, Modifier.weight(1f))
    }
}

/** 设置卡里两行之间的细线，从标题开头画起；indented 为 true 时这张卡的行前面有图标 */
@Composable
fun SettingDivider(indented: Boolean = false) {
    val start = if (indented) ROW_START + ICON_SIZE + ICON_GAP else ROW_START
    HorizontalDivider(Modifier.padding(start = start), color = MaterialTheme.colorScheme.hairline)
}

/** 设置卡里要等站点的那部分：还没取到时转圈，取不到时写原因、点了重试；和一行一样高 */
@Composable
fun SettingStatus(failure: String?, onRetry: () -> Unit) {
    Box(Modifier.fillMaxWidth().heightIn(min = ROW_HEIGHT), contentAlignment = Alignment.Center) {
        if (failure != null) ListNote(failure, action = "重试", onAction = onRetry) else ListLoading()
    }
}

/** 一行的左边：图标，标题和下面一行灰色的说明，warning 为 true 时说明是红字 */
@Composable
private fun RowTitle(title: String, icon: (@Composable () -> Unit)?, subtitle: String?, modifier: Modifier = Modifier, warning: Boolean = false) {
    val scheme = MaterialTheme.colorScheme
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        if (icon != null) {
            icon()
            Spacer(Modifier.width(ICON_GAP))
        }
        Column {
            Text(title, style = MaterialTheme.typography.bodyLarge)
            subtitle?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = if (warning) scheme.destructive else scheme.onSurfaceVariant) }
        }
    }
}

/** 设置行前面图标占的宽度，自己画的图标放在这么大的格子里，和 [TileIcon]、[LineIcon] 对齐 */
val SETTING_ICON_SIZE = ICON_SIZE
