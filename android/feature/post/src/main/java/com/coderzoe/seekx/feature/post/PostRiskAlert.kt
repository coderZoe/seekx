package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.MemberLevels
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.cautionTile
import com.coderzoe.seekx.ui.onCautionTile
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/** 一楼正文下面的交易风险提醒，照网页：内容取到后按楼主现在的等级查一次，关掉以后这次打开不再显示 */
internal class PostRiskAlert(levels: MemberLevels, feed: PostFeed, scope: CoroutineScope) {
    /** 要显示的提醒，不用提醒或者关掉了时为 null */
    var text by mutableStateOf<String?>(null)
        private set

    init {
        scope.launch {
            val content = snapshotFlow { feed.content }.first { it.loaded }
            val uid = content.op?.uid ?: return@launch
            if (!NodeSeek.checksOpLevel(content.category)) return@launch
            val level = levels.fresh(uid) ?: return@launch
            text = NodeSeek.postRiskAlert(content.category, level)
        }
    }

    fun dismiss() {
        text = null
    }
}

private val ALERT_SHAPE = RoundedCornerShape(12.dp)

/** 一楼正文下面的交易风险提醒：淡黄底，文字是网页上的原文，不折叠。点叉号关掉，这次打开不再显示 */
@Composable
internal fun RiskAlertCard(text: String, onDismiss: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(Modifier.padding(top = 12.dp).fillMaxWidth().background(scheme.cautionTile, ALERT_SHAPE).padding(start = 12.dp, end = 2.dp)) {
        CompositionLocalProvider(LocalContentColor provides scheme.onCautionTile) {
            Icon(Icons.Filled.Warning, contentDescription = null, modifier = Modifier.padding(top = 12.dp).size(16.dp))
            Spacer(Modifier.width(8.dp))
            Text(text, style = MaterialTheme.typography.bodySmall, modifier = Modifier.weight(1f).padding(vertical = 10.dp))
            PlainIconButton(onClick = onDismiss, modifier = Modifier.align(Alignment.CenterVertically).size(36.dp)) {
                Icon(Icons.Filled.Close, contentDescription = "关闭提醒", modifier = Modifier.size(16.dp))
            }
        }
    }
}
