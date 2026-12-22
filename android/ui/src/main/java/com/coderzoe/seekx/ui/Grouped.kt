package com.coderzoe.seekx.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** 分组列表（"我"页、记录页、屏蔽页这类灰底白卡的页面）在横屏和平板上内容最宽这么多，居中放，行不会被拉得很散 */
private val PAGE_MAX_WIDTH = 640.dp

/** 页面上的一行：占满宽度，但不超过 [PAGE_MAX_WIDTH]，由外面居中；分组卡片、标题、脚注和行自己就带着 */
fun Modifier.pageWidth(): Modifier = widthIn(max = PAGE_MAX_WIDTH).fillMaxWidth()

/** 分组列表里卡片的圆角，一张卡拆成一行一项画时，第一行和最后一行用它 */
private val GROUP_CARD_RADIUS = 16.dp

/** 分组列表里卡片左右离屏幕边多远 */
val GROUP_CARD_MARGIN = 16.dp

/** 分组列表里两张没有小标题的卡上下隔多远 */
val GROUP_CARD_GAP = 16.dp

/** 灰底、上面排着白卡的一页（设置、记录这些）：标题栏左边返回、中间标题，scroll 滚下去后标题栏下面有分界线；toasts 是这一页的提示 */
@Composable
fun GroupedPage(title: String, onBack: () -> Unit, scroll: ScrollableState, toasts: ToastState? = null, content: @Composable (PaddingValues) -> Unit) {
    val background = MaterialTheme.colorScheme.groupedBackground
    Scaffold(
        topBar = { TopBar(title = { Text(title) }, navigation = { BackButton(onBack) }, lined = scroll.canScrollBackward, color = background) },
        snackbarHost = { toasts?.let { ToastHost(it) } },
        containerColor = background,
        content = content,
    )
}

/** 灰底上的一张白卡 */
@Composable
fun GroupCard(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Surface(
        shape = RoundedCornerShape(GROUP_CARD_RADIUS),
        color = MaterialTheme.colorScheme.groupedCard,
        modifier = Modifier.pageWidth().then(modifier).padding(horizontal = GROUP_CARD_MARGIN),
    ) {
        Column { content() }
    }
}

/** 卡片上面的灰色小标题；action 不为 null 时右边多一个主题色的文字按钮，管下面这一组（比如"选择"），点了调 onAction */
@Composable
fun GroupTitle(text: String, modifier: Modifier = Modifier, action: String? = null, onAction: () -> Unit = {}) {
    Row(Modifier.pageWidth().then(modifier).padding(start = 32.dp, end = 32.dp, top = 22.dp, bottom = 7.dp)) {
        Text(
            text = text,
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.weight(1f).alignByBaseline(),
        )
        if (action != null) {
            Text(
                text = action,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.alignByBaseline().clickable(interactionSource = null, indication = PlainPress, role = Role.Button, onClick = onAction),
            )
        }
    }
}

/** 一张卡拆成一行一项画时这一行的形状：第一行带卡片上面的圆角，最后一行带下面的 */
fun groupRowShape(first: Boolean, last: Boolean): Shape {
    val top = if (first) GROUP_CARD_RADIUS else 0.dp
    val bottom = if (last) GROUP_CARD_RADIUS else 0.dp
    return RoundedCornerShape(topStart = top, topEnd = top, bottomStart = bottom, bottomEnd = bottom)
}

/** 一张卡拆成一行一项画时的一行，形状见 [groupRowShape]，不是第一行时顶上有一条从 dividerStart 画起的细线；onClick 不为 null 时整行能点，onClickLabel 是读屏时这个操作的名字 */
@Composable
fun GroupRow(
    first: Boolean,
    last: Boolean,
    modifier: Modifier = Modifier,
    dividerStart: Dp = GROUP_CARD_MARGIN,
    onClickLabel: String? = null,
    onClick: (() -> Unit)? = null,
    content: @Composable () -> Unit,
) {
    Column(
        Modifier.pageWidth()
            .then(modifier)
            .padding(horizontal = GROUP_CARD_MARGIN)
            .clip(groupRowShape(first, last))
            .background(MaterialTheme.colorScheme.groupedCard)
            .then(if (onClick != null) Modifier.clickable(onClickLabel = onClickLabel, onClick = onClick) else Modifier),
    ) {
        if (!first) HorizontalDivider(Modifier.padding(start = dividerStart), color = MaterialTheme.colorScheme.hairline)
        content()
    }
}
