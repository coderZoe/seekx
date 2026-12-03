package com.coderzoe.seekx.feature.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.GROUP_CARD_MARGIN
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.noticeTile
import com.coderzoe.seekx.ui.onNoticeTile
import com.coderzoe.seekx.ui.onNoticeTileVariant
import com.coderzoe.seekx.ui.pageWidth
import com.coderzoe.seekx.ui.solidButton

private val TIP_SHAPE = RoundedCornerShape(16.dp)

/** 通知没开时的一条提示："开启"，onClose 不为 null 时最右边有关掉的叉；有 detail 时 text 是粗体的标题，detail 是下面一行小一号的说明 */
@Composable
internal fun NotificationTip(text: String, onEnable: () -> Unit, modifier: Modifier = Modifier, detail: String? = null, onClose: (() -> Unit)? = null) {
    val scheme = MaterialTheme.colorScheme
    Row(
        modifier
            .pageWidth()
            .padding(horizontal = GROUP_CARD_MARGIN)
            .background(scheme.noticeTile, TIP_SHAPE)
            .padding(start = 16.dp, end = if (onClose != null) 4.dp else 12.dp, top = if (detail != null) 12.dp else 6.dp, bottom = if (detail != null) 12.dp else 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f).padding(end = 10.dp)) {
            Text(text, style = MaterialTheme.typography.bodyMedium, fontWeight = if (detail != null) FontWeight.SemiBold else null, color = scheme.onNoticeTile)
            detail?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = scheme.onNoticeTileVariant, modifier = Modifier.padding(top = 1.dp)) }
        }
        CapsuleButton("开启", onEnable, size = ButtonSize.Small, look = scheme.solidButton)
        if (onClose != null) {
            PlainIconButton(onClick = onClose) {
                Icon(Icons.Filled.Close, contentDescription = "不再提示", tint = scheme.onNoticeTile, modifier = Modifier.size(18.dp))
            }
        }
    }
}
