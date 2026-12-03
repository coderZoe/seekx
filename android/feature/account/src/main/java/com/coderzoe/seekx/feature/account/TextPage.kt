package com.coderzoe.seekx.feature.account

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.pageWidth
import kotlin.math.roundToInt

/** 段和段之间的距离 */
private val PARAGRAPH_GAP = 12.dp

/** 右下角那行小字上面多空的距离 */
private val FOOTNOTE_GAP = 12.dp

/** 小标题上面多空的距离 */
private val HEADING_GAP = 8.dp

/** 文字页里的一段：heading 为 true 时是加粗的小标题 */
internal class TextBlock(val text: String, val heading: Boolean = false)

/**
 * 隐私政策、许可证原文这类文字页（照小红书的"社区规范"）：白底上直接排字，不装进卡片；正文顶上是居中的大标题，footnote 是正文后面靠右的灰色小字（更新时间）。
 * 标题滚出屏幕后顶栏淡入标题，和帖子页一样。blocks 还没读出来时为 null
 */
@Composable
internal fun TextPage(title: String, blocks: List<TextBlock>?, onBack: () -> Unit, footnote: String? = null) {
    val scroll = rememberScrollState()
    var titleBottom by remember { mutableIntStateOf(Int.MAX_VALUE) }
    val titleInBar by remember { derivedStateOf { scroll.value >= titleBottom } }
    Scaffold(
        topBar = {
            TopBar(
                title = {
                    AnimatedVisibility(titleInBar, enter = fadeIn(), exit = fadeOut()) {
                        Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
            )
        },
        containerColor = MaterialTheme.colorScheme.surface,
    ) { padding ->
        Column(Modifier.padding(padding).fillMaxSize().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
            Column(
                Modifier.pageWidth().padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 32.dp),
                verticalArrangement = Arrangement.spacedBy(PARAGRAPH_GAP),
            ) {
                Text(
                    title,
                    style = MaterialTheme.typography.headlineSmall,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().onGloballyPositioned { titleBottom = (it.positionInParent().y + it.size.height).roundToInt() },
                )
                blocks?.forEach { block ->
                    if (block.heading) {
                        Text(block.text, style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(top = HEADING_GAP))
                    } else {
                        Text(block.text, style = MaterialTheme.typography.bodyLarge)
                    }
                }
                if (blocks != null && footnote != null) {
                    Text(
                        footnote,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.outline,
                        textAlign = TextAlign.End,
                        modifier = Modifier.fillMaxWidth().padding(top = FOOTNOTE_GAP),
                    )
                }
            }
        }
    }
}
