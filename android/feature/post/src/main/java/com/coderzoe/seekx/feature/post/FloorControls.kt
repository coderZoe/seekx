package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.ButtonPress
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.ValueSlider
import kotlin.math.roundToInt

private val REPLY_BUTTON_SIZE = 46.dp
private val REPLY_BUTTON_SHAPE = RoundedCornerShape(16.dp)
private val REPLY_BUTTON_ELEVATION = 6.dp

/** 底部浮着的楼层指示和回复按钮离列表底边多远 */
private val CONTROL_MARGIN = 16.dp

/** 底部浮着的楼层指示和回复按钮最高到哪：到回复按钮的顶上，页面的提示排在它上面 */
internal val FLOOR_CONTROLS_HEIGHT = CONTROL_MARGIN + REPLY_BUTTON_SIZE

/** 浮在列表底部的：正中是楼层指示，正在取跳转目标所在的页时上面写正在跳到第几层；onCompose 不为 null 时右下角有回复按钮。jumpable 是能不能点楼层指示跳转 */
@Composable
internal fun BoxScope.FloorControls(feed: PostFeed, listState: LazyListState, positions: IntArray, jumpable: Boolean, onCompose: (() -> Unit)?) {
    Column(
        Modifier.align(Alignment.BottomCenter).padding(bottom = CONTROL_MARGIN),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        JumpPill(feed.pendingFloor)
        FloorPill(listState, positions, feed.content.floorCount, feed.content.pageCount, jumpable, onJump = feed::jumpTo)
    }
    if (onCompose != null) ReplyButton(onCompose, Modifier.align(Alignment.BottomEnd).padding(CONTROL_MARGIN))
}

/** 右下角的回复按钮，样子照组件库的悬浮按钮，按下效果用 app 自己的 */
@Composable
private fun ReplyButton(onClick: () -> Unit, modifier: Modifier) {
    Box(
        modifier
            .minimumInteractiveComponentSize()
            .clickable(interactionSource = null, indication = ButtonPress, role = Role.Button, onClick = onClick)
            .size(REPLY_BUTTON_SIZE)
            .shadow(REPLY_BUTTON_ELEVATION, REPLY_BUTTON_SHAPE)
            .background(MaterialTheme.colorScheme.primaryContainer, REPLY_BUTTON_SHAPE),
        contentAlignment = Alignment.Center,
    ) {
        Icon(painterResource(UiR.drawable.ic_reply), contentDescription = "回复帖子", tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(20.dp))
    }
}

/** 取跳转目标所在的页时显示正在跳到第 pending 层，没在跳时什么也不画 */
@Composable
private fun JumpPill(pending: Int?) {
    if (pending == null) return
    Pill("正在跳到 #$pending…", enabled = false) {}
}

/** 看到的楼层 / 总楼层，看到的楼层以屏幕最下面的一行为准，点击选择要跳到的楼层 */
@Composable
private fun FloorPill(listState: LazyListState, positions: IntArray, total: Int?, pageCount: Int, jumpable: Boolean, onJump: (Int) -> Unit) {
    val current by remember(positions) {
        derivedStateOf {
            val lastVisible = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            positions.getOrElse(lastVisible) { 0 }
        }
    }
    var choosing by remember { mutableStateOf(false) }
    Pill(if (total == null) "#$current" else "$current / $total", enabled = jumpable) { choosing = true }
    if (choosing) {
        FloorPicker(
            current = current,
            total = total ?: NodeSeek.lastFloorOfPage(pageCount),
            onDismiss = { choosing = false },
            onConfirm = onJump,
        )
    }
}

@Composable
private fun FloorPicker(current: Int, total: Int, onDismiss: () -> Unit, onConfirm: (Int) -> Unit) {
    var floor by remember { mutableFloatStateOf(current.toFloat()) }
    Alert(
        onDismiss = onDismiss,
        title = "跳到 #${floor.roundToInt()}",
        actions = listOf(DialogAction("取消") {}, DialogAction("跳转") { onConfirm(floor.roundToInt()) }),
    ) {
        ValueSlider(value = floor, onValueChange = { floor = it }, valueRange = 0f..total.toFloat())
    }
}

@Composable
private fun Pill(text: String, enabled: Boolean = true, onClick: () -> Unit) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelLarge,
        color = MaterialTheme.colorScheme.primary,
        modifier = Modifier
            .minimumInteractiveComponentSize()
            .clickable(enabled = enabled, interactionSource = null, indication = ButtonPress, role = Role.Button, onClick = onClick)
            .shadow(4.dp, CircleShape)
            .background(MaterialTheme.colorScheme.surfaceContainerHighest, CircleShape)
            .padding(horizontal = 16.dp, vertical = 8.dp),
    )
}
