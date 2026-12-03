package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.data.Visit
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.clockTime
import com.coderzoe.seekx.ui.dayTitle
import com.coderzoe.seekx.ui.fadedText
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.localDay

/** 搜索结果：顶栏下面一张白卡，和浏览历史列表里的卡片一样，结果多时在卡片里滚动，每条写哪天几点看的；一条都没有时写"没有找到" */
@Composable
internal fun HistoryResults(results: List<Visit>, query: String, onOpen: (Visit) -> Unit, modifier: Modifier = Modifier) {
    val scheme = MaterialTheme.colorScheme
    GroupCard(modifier.padding(vertical = 8.dp)) {
        if (results.isEmpty()) {
            Text(
                text = "没有找到",
                style = MaterialTheme.typography.bodyMedium,
                color = scheme.fadedText,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().padding(vertical = 22.dp),
            )
        } else {
            LazyColumn {
                itemsIndexed(results, key = { _, visit -> visit.postId }) { index, visit ->
                    Column(Modifier.clickable { onOpen(visit) }) {
                        if (index > 0) HorizontalDivider(Modifier.padding(start = VISIT_PADDING), color = scheme.hairline)
                        VisitRow(visit, highlight = query, time = "${dayTitle(localDay(visit.time))} ${clockTime(visit.time)}")
                    }
                }
            }
        }
    }
}
