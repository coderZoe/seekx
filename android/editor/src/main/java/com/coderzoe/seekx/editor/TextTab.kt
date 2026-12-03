package com.coderzoe.seekx.editor

import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectable
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.PlainPress
import com.coderzoe.seekx.ui.unselected

/** 一排里的文字标签：选中的用正文颜色加粗，没选中的淡一些，按下时变淡 */
@Composable
internal fun TextTab(label: String, selected: Boolean, onClick: () -> Unit) {
    Text(
        text = label,
        style = MaterialTheme.typography.labelLarge,
        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
        color = if (selected) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.unselected,
        modifier = Modifier
            .minimumInteractiveComponentSize()
            .selectable(selected = selected, interactionSource = null, indication = PlainPress, role = Role.Tab, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 10.dp),
    )
}
