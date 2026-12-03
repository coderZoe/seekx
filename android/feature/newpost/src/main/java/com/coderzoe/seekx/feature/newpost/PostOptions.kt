package com.coderzoe.seekx.feature.newpost

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Category
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.PostingNotice
import com.coderzoe.seekx.core.ReadLimit
import com.coderzoe.seekx.editor.OptionChip
import com.coderzoe.seekx.editor.PostOptionRow
import com.coderzoe.seekx.editor.ReadLimitChip
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.BottomPanel
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.cautionTile
import com.coderzoe.seekx.ui.fill
import com.coderzoe.seekx.ui.onCautionTile

/** 板块面板里一行几个，13 个板块排四行 */
private const val CATEGORY_COLUMNS = 4
private val CELL_HEIGHT = 40.dp
private val CELL_SHAPE = RoundedCornerShape(12.dp)
private val NOTICE_SHAPE = RoundedCornerShape(12.dp)

/** 工具栏上方的两枚胶囊：板块、阅读限制；没选板块时那一枚是主题色的"选择板块" */
@Composable
internal fun PostOptions(
    category: Category?,
    readLimit: ReadLimit?,
    readLimits: List<ReadLimit?>,
    onPickCategory: () -> Unit,
    onReadLimit: (ReadLimit?) -> Unit,
) = PostOptionRow {
    OptionChip(painterResource(R.drawable.ic_category), category?.name ?: "选择板块", unset = category == null, onClick = onPickCategory)
    ReadLimitChip(readLimit, readLimits, onReadLimit)
}

/** 选板块：从底部升起的面板，板块四个一行，选中的那格是主题色，点一格就选好、面板收起；下面是网页发帖页的"重要提醒"原文；还不知道有哪些板块时转圈 */
@Composable
internal fun CategoryPanel(categories: List<Category>, selected: String?, onPick: (Category) -> Unit, onDismiss: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    BottomPanel(onDismiss) { modal ->
        Box(Modifier.fillMaxWidth().padding(bottom = 16.dp)) {
            Text("板块", style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center, modifier = Modifier.align(Alignment.Center))
            PlainIconButton(onClick = { modal.dismiss(onDismiss) }, modifier = Modifier.align(Alignment.CenterEnd).size(32.dp)) {
                Icon(Icons.Filled.Close, contentDescription = "关闭", tint = scheme.onSurfaceVariant, modifier = Modifier.size(20.dp))
            }
        }
        if (categories.isEmpty()) {
            Box(Modifier.fillMaxWidth().height(CELL_HEIGHT * 2), contentAlignment = Alignment.Center) { ArcSpinner(24.dp, scheme.primary) }
        }
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            categories.chunked(CATEGORY_COLUMNS).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    row.forEach { category ->
                        CategoryCell(category.name, category.key == selected, Modifier.weight(1f)) {
                            onPick(category)
                            modal.dismiss(onDismiss)
                        }
                    }
                    repeat(CATEGORY_COLUMNS - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
        Spacer(Modifier.height(16.dp))
        PostingNoticeCard(NodeSeek.postingNotice)
    }
}

@Composable
private fun CategoryCell(name: String, selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Box(
        modifier
            .heightIn(min = CELL_HEIGHT)
            .clip(CELL_SHAPE)
            .background(if (selected) scheme.primaryContainer else scheme.fill)
            .then(if (selected) Modifier.border(1.5.dp, scheme.primary, CELL_SHAPE) else Modifier)
            .clickable(role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            name,
            style = if (selected) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyMedium,
            color = if (selected) scheme.onPrimaryContainer else scheme.onSurface,
            modifier = Modifier.padding(horizontal = 4.dp, vertical = 8.dp),
        )
    }
}

/** 网页发帖页的"重要提醒"：标题前一个警告图标，几条规则一条一行，最后一句单独一行 */
@Composable
private fun PostingNoticeCard(notice: PostingNotice) {
    val scheme = MaterialTheme.colorScheme
    val style = MaterialTheme.typography.bodySmall.copy(color = scheme.onCautionTile)
    Column(
        Modifier.fillMaxWidth().background(scheme.cautionTile, NOTICE_SHAPE).padding(horizontal = 12.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Icon(Icons.Filled.Warning, contentDescription = null, tint = scheme.onCautionTile, modifier = Modifier.size(16.dp))
            Text(notice.title, style = MaterialTheme.typography.labelLarge.copy(color = scheme.onCautionTile))
        }
        notice.rules.forEach { rule ->
            Row {
                Text("•", style = style, modifier = Modifier.padding(start = 4.dp, end = 6.dp))
                Text(rule, style = style)
            }
        }
        Text(notice.closing, style = style)
    }
}
