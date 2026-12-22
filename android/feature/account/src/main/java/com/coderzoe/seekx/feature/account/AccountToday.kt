package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.TodayProgress
import com.coderzoe.seekx.ui.EqualColumns
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.gained

private val TODAY_BONE = 36.dp

private val CHECK_IN_SHAPE = RoundedCornerShape(10.dp)

/** 今天的进度：progress 为 null 时还没取到，loading 表示正在取，reachable 为 false 时登录已失效、取不到；点签到那一格调 onOpenCheckIn 进签到页 */
internal class Today(val progress: TodayProgress?, val loading: Boolean, val reachable: Boolean, val onOpenCheckIn: () -> Unit)

/** 今天的四项，只有字，放在我的信息下面、只靠间距分开：签到、发帖得鸡腿、评论得鸡腿、免费投喂；拿到的数照常、"/上限"小一号淡一些，签过了是绿色的"+N"。签到那一格点了进签到页 */
@Composable
internal fun TodayRow(today: Today) {
    val progress = today.progress
    val gauges = listOf(
        progress?.let { it.postCoins to it.maxPostCoins } to "发帖得鸡腿",
        progress?.let { it.commentCoins to it.maxCommentCoins } to "评论得鸡腿",
        progress?.let { it.freeLikes.used to it.freeLikes.max } to "免费投喂",
    )
    Skeleton(active = today.loading) {
        EqualColumns(spacing = 12.dp, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 16.dp)) {
            CheckInCell(today)
            gauges.forEach { (value, label) -> TodayCell(label) { TodayValue(value?.let { (done, max) -> outOf(done, max) }, today.reachable) } }
        }
    }
}

/** 签到那一格，点了进签到页：签过了是绿色的"+N 已签到"；没签时是签到按钮的样子 */
@Composable
private fun CheckInCell(today: Today) {
    val scheme = MaterialTheme.colorScheme
    val gain = today.progress?.checkIn
    val open = Modifier.clickable(onClickLabel = "打开签到页", onClick = today.onOpenCheckIn)
    when {
        today.progress == null -> TodayCell("签到", open) { TodayValue(null, today.reachable) }
        gain != null -> TodayCell("已签到", open) { TodayValue(AnnotatedString("+$gain"), today.reachable, scheme.gained) }
        else -> TodayCell(NodeSeek.CHECK_IN_UNSIGNED, open) {
            Box(Modifier.clip(CHECK_IN_SHAPE).background(scheme.primary).padding(horizontal = 12.dp, vertical = 2.dp)) {
                Text("签到", style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold), color = scheme.onPrimary)
            }
        }
    }
}

/** 今天四项的一格：上面是 value，下面是名字 */
@Composable
private fun TodayCell(label: String, modifier: Modifier = Modifier, value: @Composable () -> Unit) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        value()
        Text(
            text = label,
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
        )
    }
}

/** 今天四项里的数，为 null 时没有：还没取到画成灰块，登录已失效取不到（reachable 为 false）写"—" */
@Composable
private fun TodayValue(value: AnnotatedString?, reachable: Boolean, color: Color = Color.Unspecified) {
    val style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold)
    when {
        value != null -> Text(value, style = style, color = color)
        reachable -> TextBone(style, Modifier.width(TODAY_BONE))
        else -> Text("—", style = style, color = MaterialTheme.colorScheme.outline)
    }
}

/** "已经拿了几个/上限"：拿到的数照常，"/上限"小一号、淡一些 */
@Composable
private fun outOf(done: Int, max: Int): AnnotatedString {
    val limit = SpanStyle(fontSize = MaterialTheme.typography.labelMedium.fontSize, fontWeight = FontWeight.Normal, color = MaterialTheme.colorScheme.outline)
    return buildAnnotatedString {
        append(done.toString())
        withStyle(limit) { append("/$max") }
    }
}
