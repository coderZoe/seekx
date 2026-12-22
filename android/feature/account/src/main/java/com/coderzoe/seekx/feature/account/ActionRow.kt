package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.settingFocus

/** 居中的那一行最矮多高，和设置行一样 */
private val ACTION_ROW_HEIGHT = 52.dp

/** 卡片里居中的一行字，点了做一件事（切换账号、登录、退出登录、测试连接）；enabled 为 false 时灰字、点了没反应。设置搜索按 title 找这一行，字会跟着状态变时写固定的那个 */
@Composable
internal fun ActionRow(text: String, color: Color, enabled: Boolean = true, title: String = text, onClick: () -> Unit) {
    Box(Modifier.settingFocus(title).fillMaxWidth().heightIn(min = ACTION_ROW_HEIGHT).clickable(enabled = enabled, onClick = onClick), contentAlignment = Alignment.Center) {
        Text(text, style = MaterialTheme.typography.bodyLarge, color = if (enabled) color else MaterialTheme.colorScheme.outline)
    }
}
