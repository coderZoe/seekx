package com.coderzoe.seekx.feature.home

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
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
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Sort
import com.coderzoe.seekx.ui.PopupMenu
import com.coderzoe.seekx.ui.PopupMenuItem

/** 标题离左边的按钮多远 */
private val TITLE_AFTER_BUTTON = 4.dp

/** 左边没有按钮时标题离顶栏的边多远，加上顶栏自己的留白共 16，和首页菜单图标的左边对齐 */
private val TITLE_ALONE = 12.dp

private val Sort.label: String
    get() = when (this) {
        Sort.ReplyTime -> "新评论"
        Sort.PostTime -> "新帖子"
    }

/** 帖子列表页顶栏的标题：名字后面跟着排序菜单（新评论、新帖子）；afterButton 为 true 时左边有按钮（分区菜单、返回） */
@Composable
internal fun SortedTitle(title: String, sort: Sort, afterButton: Boolean, onSelectSort: (Sort) -> Unit) {
    Row(Modifier.padding(start = if (afterButton) TITLE_AFTER_BUTTON else TITLE_ALONE), verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = MaterialTheme.typography.headlineSmall, maxLines = 1)
        SortMenu(sort, onSelectSort)
    }
}

@Composable
private fun SortMenu(sort: Sort, onSelect: (Sort) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box(Modifier.padding(start = 8.dp)) {
        Row(
            Modifier.clip(RoundedCornerShape(8.dp)).clickable { open = true }.padding(start = 8.dp, top = 4.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(sort.label, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Icon(Icons.Filled.ArrowDropDown, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        PopupMenu(expanded = open, onDismiss = { open = false }) {
            Sort.entries.forEach { option ->
                PopupMenuItem(
                    text = option.label,
                    checked = option == sort,
                    onClick = {
                        open = false
                        onSelect(option)
                    },
                )
            }
        }
    }
}
