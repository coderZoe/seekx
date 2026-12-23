package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.ContentBlock
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.ReplyMarks
import com.coderzoe.seekx.ui.Signature
import com.coderzoe.seekx.ui.hairline

/** 一层楼里的一行：onToggleReplies 展开或收起回复，onFindMore 在回复里找不到被回复的楼层时往后取，onOpenImage 点了正文里的图片 */
@Composable
internal fun FloorRowView(
    row: FloorRow,
    actions: FloorActions?,
    context: ContentContext,
    levels: AuthorLevels,
    flash: FloorFlash,
    onToggleReplies: (FloorId) -> Unit,
    onToggleFolded: (floor: Int) -> Unit,
    onFindMore: () -> Unit,
    onDismissRiskAlert: () -> Unit,
    onOpenImage: (floor: Int, url: String) -> Unit,
) {
    val flashColor = MaterialTheme.colorScheme.tertiaryContainer
    Column(Modifier.fillMaxWidth().flashing(row.id, flash, flashColor)) {
        Column(Modifier.padding(horizontal = 16.dp)) {
            when (row) {
                is FloorRow.Head -> FloorHead(row.comment, context, hot = row.id.hot && row.comment.hot, levels)
                is FloorRow.Folded -> FoldedFloor(row) { onToggleFolded(row.id.floor) }
                is FloorRow.Content -> {
                    val openImage by rememberUpdatedState(onOpenImage)
                    val floorContext = remember(context, row.id.floor) { context.copy(openImage = { url -> openImage(row.id.floor, url) }) }
                    ContentBlock(row.block, floorContext, row.first, row.last, row.targets)
                }
                is FloorRow.Marks -> ReplyMarks(row.targets, context, trimTop = row.first)
                is FloorRow.RiskAlert -> RiskAlertCard(row.text, onDismissRiskAlert)
                is FloorRow.Signature -> Signature(row.inlines, context)
                is FloorRow.Foot -> FloorFoot(row, actions) { onToggleReplies(row.id) }
                is FloorRow.Replies -> ReplyList(row, context, onFindMore = onFindMore) { onToggleReplies(row.id) }
            }
        }
        if (row.divider) FloorDivider()
    }
}

/** 楼层之间的分隔线，贯穿整个屏幕 */
@Composable
internal fun FloorDivider() {
    HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.hairline)
}
