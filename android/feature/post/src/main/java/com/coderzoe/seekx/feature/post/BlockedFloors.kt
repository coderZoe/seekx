package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.softFill

/** 折着的楼层写什么：不写名字，屏蔽本来就是不想看到这个人 */
private fun foldedText(floor: Int) = "已屏蔽的回复 · #$floor"

/** 屏蔽的人的楼层选了折叠时代替整层的一行：左边"已屏蔽的回复 · #N"，右边"点开看"或"收起"，整行能点 */
@Composable
internal fun FoldedFloor(row: FloorRow.Folded, onToggle: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onToggle).padding(vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Icon(painterResource(UiR.drawable.ic_block), contentDescription = null, tint = scheme.outline, modifier = Modifier.size(18.dp))
        Text(foldedText(row.id.floor), style = MaterialTheme.typography.bodyMedium, color = scheme.outline, modifier = Modifier.weight(1f))
        Text(if (row.open) "收起" else "点开看", style = MaterialTheme.typography.bodyMedium, color = scheme.onSurfaceVariant)
        Icon(
            if (row.open) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown,
            contentDescription = null,
            tint = scheme.onSurfaceVariant,
            modifier = Modifier.size(20.dp),
        )
    }
}

/** 楼层下面回复列表里屏蔽的人的那一条：和别的回复一样的小卡，只写"已屏蔽的回复 · #N"，点了跳到那一层（那一层也折着，能点开） */
@Composable
internal fun FoldedReplyCard(floor: Int, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val shape = RoundedCornerShape(12.dp)
    Row(
        Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(scheme.softFill)
            .border(1.dp, scheme.hairline, shape)
            .clickable(onClick = onClick)
            .padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Icon(painterResource(UiR.drawable.ic_block), contentDescription = null, tint = scheme.outline, modifier = Modifier.size(16.dp))
        Text(foldedText(floor), style = MaterialTheme.typography.bodyMedium, color = scheme.outline)
    }
}
