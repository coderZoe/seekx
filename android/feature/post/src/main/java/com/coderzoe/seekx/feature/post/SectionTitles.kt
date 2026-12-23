package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.sectionBand
import com.coderzoe.seekx.ui.tangerineAccent

private val SECTION_TITLE_PADDING = PaddingValues(start = 16.dp, top = 14.dp, end = 16.dp, bottom = 2.dp)
private val SECTION_BAND = 8.dp
private val FLAME_SIZE = 17.dp

/** 热门回复的小标题：火焰图标加文字，都用热门的颜色 */
@Composable
internal fun HotTitle() {
    val accent = MaterialTheme.colorScheme.tangerineAccent
    Row(Modifier.fillMaxWidth().padding(SECTION_TITLE_PADDING), verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(R.drawable.ic_flame), contentDescription = null, tint = accent, modifier = Modifier.size(FLAME_SIZE))
        Spacer(Modifier.width(6.dp))
        Text("热门回复", style = MaterialTheme.typography.titleMedium, color = accent)
    }
}

/** 楼层列表上面的小标题，上面一道色带和前面隔开，后面跟回复数（不知道时不写）。平常是"全部回复"，只看楼主时是"楼主的回复" */
@Composable
internal fun AllTitle(text: String, count: Int?) {
    val scheme = MaterialTheme.colorScheme
    Column(Modifier.fillMaxWidth()) {
        Box(Modifier.fillMaxWidth().height(SECTION_BAND).background(scheme.sectionBand))
        Row(Modifier.padding(SECTION_TITLE_PADDING), verticalAlignment = Alignment.CenterVertically) {
            Text(text, style = MaterialTheme.typography.titleMedium)
            if (count != null) {
                Spacer(Modifier.width(6.dp))
                Text("$count", style = MaterialTheme.typography.bodySmall, color = scheme.outline)
            }
        }
    }
}
