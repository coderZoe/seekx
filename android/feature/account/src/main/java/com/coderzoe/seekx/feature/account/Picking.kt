package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.saveable.Saver
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.GROUP_CARD_MARGIN
import com.coderzoe.seekx.ui.destructiveButton
import com.coderzoe.seekx.ui.groupedBackground

/* 列表多选删除共用的几样：浏览历史、Cloudflare 地址 */

private val PICK_MARK = 22.dp
private val PICK_MARK_BORDER = 1.5.dp
private val PICK_CHECK = 16.dp
private val PICK_BAR_HEIGHT = 64.dp
private val DELETE_BUTTON_MIN_WIDTH = 112.dp

/** 多选时的圆圈：选中时是实心的主题色圆圈里一个勾，没选中时是空心的 */
@Composable
internal fun PickMark(picked: Boolean, modifier: Modifier = Modifier) {
    val scheme = MaterialTheme.colorScheme
    Box(
        modifier
            .size(PICK_MARK)
            .clip(CircleShape)
            .then(if (picked) Modifier.background(scheme.primary) else Modifier.border(PICK_MARK_BORDER, scheme.outline, CircleShape)),
        contentAlignment = Alignment.Center,
    ) {
        if (picked) Icon(Icons.Filled.Check, contentDescription = null, tint = scheme.onPrimary, modifier = Modifier.size(PICK_CHECK))
    }
}

/** 多选时底部的一栏，和页面同一种底色：左边全选，都选上时圆圈是实心的，再点全部取消；右边删除，按钮上写 deleteText，deletable 为 false 时是灰的点不了 */
@Composable
internal fun PickBar(all: Boolean, deleteText: String, deletable: Boolean, onToggleAll: () -> Unit, onDelete: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier
            .fillMaxWidth()
            .background(scheme.groupedBackground)
            .navigationBarsPadding()
            .height(PICK_BAR_HEIGHT)
            .padding(horizontal = GROUP_CARD_MARGIN),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier
                .clip(CircleShape)
                .toggleable(all, role = Role.Checkbox, onValueChange = { onToggleAll() })
                .padding(horizontal = 4.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            PickMark(all)
            Text("全选", style = MaterialTheme.typography.bodyLarge)
        }
        Spacer(Modifier.weight(1f))
        CapsuleButton(deleteText, onDelete, Modifier.widthIn(min = DELETE_BUTTON_MIN_WIDTH), look = scheme.destructiveButton, enabled = deletable)
    }
}

/** 多选里选了哪些，转屏、换回这一页时留着 */
internal fun <T> pickedSaver(): Saver<Set<T>, ArrayList<T>> = Saver(save = { ArrayList(it) }, restore = { it.toSet() })

/** 选上或者取消 item */
internal fun <T> Set<T>.toggled(item: T): Set<T> = if (item in this) this - item else this + item
