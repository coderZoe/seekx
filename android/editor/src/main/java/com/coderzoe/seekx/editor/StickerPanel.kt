package com.coderzoe.seekx.editor

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.EditorSticker
import com.coderzoe.seekx.ui.hairline

private val STICKER_CELL = 56.dp

/** 表情面板，占着键盘的位置：上面是表情，下面按组切换；显示名字是 group 的那一组，切组时调 onGroup，group 为 null 或没有这一组时显示第一组 */
@Composable
internal fun StickerPanel(group: String?, onGroup: (String) -> Unit, onPick: (EditorSticker) -> Unit, modifier: Modifier = Modifier) {
    val groups = NodeSeek.stickerGroups
    val selected = groups.indexOfFirst { it.name == group }.coerceAtLeast(0)
    Surface(modifier.fillMaxWidth(), color = MaterialTheme.colorScheme.surfaceContainerLow) {
        Column {
            LazyVerticalGrid(
                columns = GridCells.Adaptive(STICKER_CELL),
                contentPadding = PaddingValues(8.dp),
                modifier = Modifier.weight(1f),
            ) {
                items(groups[selected].stickers, key = { it.code }) { sticker ->
                    AsyncImage(
                        model = sticker.url,
                        contentDescription = sticker.code,
                        modifier = Modifier.aspectRatio(1f).clickable { onPick(sticker) }.padding(6.dp),
                    )
                }
            }
            HorizontalDivider(color = MaterialTheme.colorScheme.hairline)
            Row(Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 8.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                groups.forEachIndexed { index, group ->
                    TextTab(group.name, selected = index == selected) { onGroup(group.name) }
                }
            }
        }
    }
}
