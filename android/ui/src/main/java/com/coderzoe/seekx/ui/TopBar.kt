package com.coderzoe.seekx.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.layoutId
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** 顶栏的高度，不算状态栏 */
val TOP_BAR_HEIGHT = 50.dp

private val BAR_PADDING = 4.dp

/** 窗口矮、标题后面跟着工具时，标题最宽多少，剩下的宽度都给工具 */
private val TOOLS_TITLE_MAX_WIDTH = 160.dp
private val TOOLS_DIVIDER_HEIGHT = 20.dp

/** 居中的标题和两边按钮之间至少留多宽 */
private val TITLE_GAP = 8.dp
private const val LINE_MS = 150

/** 顶栏：高 50，左边是 navigation，右边是 actions，标题放在整条正中间，放不下时往空的那边挪，再放不下就省略；centered 为 false 时标题从左边按钮后面开始、占满中间；tools 不为 null 时（窗口矮）标题靠左、最宽 [TOOLS_TITLE_MAX_WIDTH]，后面跟着工具，工具两边各一道竖线；底色 color 默认和页面一样，lined 为 true 时底边渐显一道细线；底色铺到状态栏下面 */
@Composable
fun TopBar(
    title: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    navigation: @Composable () -> Unit = {},
    actions: @Composable RowScope.() -> Unit = {},
    tools: (@Composable () -> Unit)? = null,
    centered: Boolean = true,
    lined: Boolean = false,
    color: Color = MaterialTheme.colorScheme.surface,
    height: Dp = TOP_BAR_HEIGHT,
) {
    val line by animateFloatAsState(if (lined) 1f else 0f, tween(LINE_MS), label = "bar line")
    val hairline = MaterialTheme.colorScheme.hairline
    Box(
        modifier
            .fillMaxWidth()
            .background(color)
            .drawBehind {
                if (line > 0f) {
                    val width = 1.dp.toPx()
                    drawRect(hairline.copy(alpha = hairline.alpha * line), Offset(0f, size.height - width), Size(size.width, width))
                }
            }
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal)),
    ) {
        CompositionLocalProvider(
            LocalTextStyle provides MaterialTheme.typography.titleLarge,
            LocalContentColor provides MaterialTheme.colorScheme.onSurface,
        ) {
            if (tools == null) {
                BarLayout(centered, height, navigation, title, actions)
            } else {
                BarLayout(centered = false, height, navigation, { TitleWithTools(title, tools) }, actions)
            }
        }
    }
}

/** 顶栏左边的返回：细线的"‹" */
@Composable
fun BackButton(onClick: () -> Unit, modifier: Modifier = Modifier, contentDescription: String = "返回") {
    PlainIconButton(onClick = onClick, modifier = modifier) { Icon(painterResource(R.drawable.ic_back), contentDescription = contentDescription) }
}

/** 标题后面跟着工具：标题最宽 [TOOLS_TITLE_MAX_WIDTH]，工具占满剩下的宽度，两边各一道竖线 */
@Composable
private fun TitleWithTools(title: @Composable () -> Unit, tools: @Composable () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.widthIn(max = TOOLS_TITLE_MAX_WIDTH)) { title() }
        ToolsDivider()
        Box(Modifier.weight(1f)) { tools() }
        ToolsDivider()
    }
}

@Composable
private fun ToolsDivider() {
    VerticalDivider(Modifier.padding(horizontal = 6.dp).height(TOOLS_DIVIDER_HEIGHT), color = MaterialTheme.colorScheme.hairline)
}

/** 左边按钮、标题、右边按钮排成一条：居中时标题能用两边按钮之间的全部宽度，尽量对准整条的中线 */
@Composable
private fun BarLayout(
    centered: Boolean,
    height: Dp,
    navigation: @Composable () -> Unit,
    title: @Composable () -> Unit,
    actions: @Composable RowScope.() -> Unit,
) {
    Layout(
        content = {
            Box(Modifier.layoutId(NAVIGATION), contentAlignment = Alignment.Center) { navigation() }
            Box(Modifier.layoutId(TITLE), contentAlignment = if (centered) Alignment.Center else Alignment.CenterStart) { title() }
            Row(Modifier.layoutId(ACTIONS), verticalAlignment = Alignment.CenterVertically, content = actions)
        },
        modifier = Modifier.fillMaxWidth().heightIn(min = height).padding(horizontal = BAR_PADDING),
    ) { measurables, constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val navigationPlaceable = measurables.first { it.layoutId == NAVIGATION }.measure(loose)
        val actionsPlaceable = measurables.first { it.layoutId == ACTIONS }.measure(loose)
        val width = constraints.maxWidth
        val gap = if (centered) TITLE_GAP.roundToPx() else 0
        val start = navigationPlaceable.width + gap
        val room = (width - actionsPlaceable.width - gap - start).coerceAtLeast(0)
        val titleConstraints = if (centered) Constraints(maxWidth = room) else Constraints.fixedWidth(room)
        val titlePlaceable = measurables.first { it.layoutId == TITLE }.measure(titleConstraints)
        val barHeight = maxOf(constraints.minHeight, navigationPlaceable.height, actionsPlaceable.height, titlePlaceable.height)
        layout(width, barHeight) {
            navigationPlaceable.placeRelative(0, (barHeight - navigationPlaceable.height) / 2)
            actionsPlaceable.placeRelative(width - actionsPlaceable.width, (barHeight - actionsPlaceable.height) / 2)
            val titleX = if (centered) ((width - titlePlaceable.width) / 2).coerceIn(start, start + room - titlePlaceable.width) else start
            titlePlaceable.placeRelative(titleX, (barHeight - titlePlaceable.height) / 2)
        }
    }
}

private const val NAVIGATION = "navigation"
private const val TITLE = "title"
private const val ACTIONS = "actions"
