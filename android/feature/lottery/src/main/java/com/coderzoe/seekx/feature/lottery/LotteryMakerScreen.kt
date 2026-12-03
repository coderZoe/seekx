package com.coderzoe.seekx.feature.lottery

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.LotteryDraw
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.editor.LotteryFields
import com.coderzoe.seekx.editor.rememberLotteryForm
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.pageWidth
import com.coderzoe.seekx.ui.rememberCopyText
import com.coderzoe.seekx.ui.solidButton

/** 复制到剪贴板时这条内容的说明 */
private const val CLIP_LABEL = "开奖链接"

/** 幸运抽奖：照网页的抽奖页生成开奖链接，表单和编辑器里插入抽奖的一样；生成后一张结果卡，能复制链接、复制为markdown */
@Composable
fun LotteryMakerScreen(onBack: () -> Unit) {
    val form = rememberLotteryForm(postId = null)
    var draw by rememberSaveable(stateSaver = DRAW_SAVER) { mutableStateOf<LotteryDraw?>(null) }
    val toasts = remember { ToastState() }
    val copy = rememberCopyText(toasts::show)
    val scroll = rememberScrollState()
    Scaffold(
        topBar = {
            TopBar(
                title = { Text("幸运抽奖") },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Column(Modifier.padding(padding).fillMaxSize().imePadding().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
            Column(Modifier.pageWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                LotteryFields(form)
                CapsuleButton(
                    "生成链接",
                    { draw = form.generate() },
                    Modifier.fillMaxWidth().padding(top = 16.dp, bottom = 8.dp),
                    size = ButtonSize.Large,
                    look = MaterialTheme.colorScheme.solidButton,
                )
            }
            draw?.let { GeneratedLink(it, copy) }
        }
    }
}

/** 生成的开奖链接：一张卡，上面是链接，下面左边复制链接、右边复制为markdown，中间一道细线 */
@Composable
private fun GeneratedLink(draw: LotteryDraw, copy: (label: String, text: String) -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val link = NodeSeek.lotteryLink(draw)
    GroupCard(Modifier.padding(top = 12.dp, bottom = 24.dp)) {
        Text("开奖链接", style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant, modifier = Modifier.padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 4.dp))
        Text(
            link,
            style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
            modifier = Modifier.padding(start = 14.dp, end = 14.dp, bottom = 12.dp),
        )
        HorizontalDivider(color = scheme.hairline)
        Row(Modifier.height(IntrinsicSize.Min)) {
            CopyAction("复制链接", Modifier.weight(1f)) { copy(CLIP_LABEL, link) }
            VerticalDivider(color = scheme.hairline)
            CopyAction("复制为markdown", Modifier.weight(1f)) { copy(CLIP_LABEL, NodeSeek.lotterySnippet(draw)) }
        }
    }
}

/** 结果卡下面的一个按钮：主色的字，整块能点 */
@Composable
private fun CopyAction(text: String, modifier: Modifier, onClick: () -> Unit) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelLarge,
        fontWeight = FontWeight.SemiBold,
        color = MaterialTheme.colorScheme.primary,
        textAlign = TextAlign.Center,
        modifier = modifier.clickable(onClick = onClick).padding(vertical = 13.dp),
    )
}

/** 页面重建时记住生成过的那次抽奖 */
private val DRAW_SAVER = listSaver<LotteryDraw?, Any>(
    save = { draw -> draw?.let { listOf(it.postId, it.revealTime, it.count, it.start, it.removeDuplicated) }.orEmpty() },
    restore = { values -> if (values.isEmpty()) null else LotteryDraw(values[0] as Long, values[1] as Long, values[2] as Int, values[3] as Int, values[4] as Boolean) },
)
