package com.coderzoe.seekx.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.temporal.ChronoUnit
import kotlin.math.abs

/** 滚轮露出几格，选中的是中间那格；上下各留两格空白，第一项和最后一项也能停在中间 */
private const val VISIBLE_ROWS = 5
private const val EDGE_ROWS = 2

/** 一格比字的行高多出的上下留白，字放大时一格跟着变高 */
private val ROW_PADDING = 18.dp
private val BAND_SHAPE = RoundedCornerShape(10.dp)

/** 离中间每远一格淡多少、最淡多淡，缩小多少、最小多小 */
private const val FADE_PER_ROW = 0.35f
private const val MIN_ALPHA = 0.2f
private const val SHRINK_PER_ROW = 0.06f
private const val MIN_SCALE = 0.85f

/** 日期一列和时、分、秒一列的宽度比 */
private const val DATE_WEIGHT = 2.4f

private val WEEKDAYS = listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")

/** 选日期和时间的面板，照苹果、微信：从底部升起，四列滚轮依次是日期、时、分、秒，中间那一格是选中的，能选的日子从 initial 往前 [DATE_PICKER_DAYS_BEFORE] 天、往后 [DATE_PICKER_DAYS_AFTER] 天；"现在"滚到此刻，"完成"先收起再交出选好的时间，"取消"、点外面、按返回都不改 */
@Composable
fun DateTimePanel(title: String, initial: LocalDateTime, onDismiss: () -> Unit, onDone: (LocalDateTime) -> Unit) {
    val today = remember { LocalDate.now() }
    val firstDay = remember(initial) { initial.toLocalDate().minusDays(DATE_PICKER_DAYS_BEFORE) }
    val dayCount = (DATE_PICKER_DAYS_BEFORE + DATE_PICKER_DAYS_AFTER + 1).toInt()
    val days = rememberLazyListState(DATE_PICKER_DAYS_BEFORE.toInt())
    val hours = rememberLazyListState(initial.hour)
    val minutes = rememberLazyListState(initial.minute)
    val seconds = rememberLazyListState(initial.second)
    val scope = rememberCoroutineScope()

    fun chosen(): LocalDateTime =
        LocalDateTime.of(firstDay.plusDays(days.selected().toLong()), LocalTime.of(hours.selected(), minutes.selected(), seconds.selected()))

    fun scrollToNow() {
        val now = LocalDateTime.now()
        val day = ChronoUnit.DAYS.between(firstDay, now.toLocalDate()).toInt().coerceIn(0, dayCount - 1)
        listOf(days to day, hours to now.hour, minutes to now.minute, seconds to now.second).forEach { (wheel, index) ->
            scope.launch { wheel.animateScrollToItem(index) }
        }
    }

    BottomPanel(onDismiss) { modal ->
        Row(verticalAlignment = Alignment.CenterVertically) {
            PlainTextButton("取消", { modal.dismiss(onDismiss) })
            Text(title, style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            PlainTextButton("完成", {
                val value = chosen()
                modal.dismiss { onDone(value) }
            })
        }
        Spacer(Modifier.height(8.dp))
        val rowHeight = with(LocalDensity.current) { MaterialTheme.typography.bodyLarge.lineHeight.toDp() } + ROW_PADDING
        Box(Modifier.fillMaxWidth().height(rowHeight * VISIBLE_ROWS)) {
            Box(Modifier.align(Alignment.Center).fillMaxWidth().height(rowHeight).clip(BAND_SHAPE).background(MaterialTheme.colorScheme.surfaceContainerHighest))
            Row(Modifier.fillMaxSize()) {
                Wheel(days, dayCount, rowHeight, Modifier.weight(DATE_WEIGHT)) { dayLabel(firstDay.plusDays(it.toLong()), today) }
                Wheel(hours, HOURS, rowHeight, Modifier.weight(1f), ::twoDigits)
                Wheel(minutes, MINUTES, rowHeight, Modifier.weight(1f), ::twoDigits)
                Wheel(seconds, MINUTES, rowHeight, Modifier.weight(1f), ::twoDigits)
            }
        }
        Spacer(Modifier.height(10.dp))
        CapsuleButton("现在", ::scrollToNow, Modifier.align(Alignment.CenterHorizontally), size = ButtonSize.Small)
    }
}

/** 一列滚轮：松手后停在最近的一格，离中间越远字越淡越小 */
@Composable
private fun Wheel(state: LazyListState, count: Int, rowHeight: Dp, modifier: Modifier, label: (Int) -> String) {
    val rowPx = with(LocalDensity.current) { rowHeight.toPx() }
    LazyColumn(
        modifier = modifier.fillMaxSize(),
        state = state,
        flingBehavior = rememberSnapFlingBehavior(state),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        items(EDGE_ROWS) { Spacer(Modifier.height(rowHeight)) }
        items(count) { index ->
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(rowHeight)
                    .graphicsLayer {
                        val distance = abs(index - (state.firstVisibleItemIndex + state.firstVisibleItemScrollOffset / rowPx))
                        alpha = (1f - distance * FADE_PER_ROW).coerceAtLeast(MIN_ALPHA)
                        val scale = (1f - distance * SHRINK_PER_ROW).coerceAtLeast(MIN_SCALE)
                        scaleX = scale
                        scaleY = scale
                    },
                contentAlignment = Alignment.Center,
            ) {
                Text(label(index), style = MaterialTheme.typography.bodyLarge, maxLines = 1, softWrap = false)
            }
        }
        items(EDGE_ROWS) { Spacer(Modifier.height(rowHeight)) }
    }
}

/** 停在中间的是第几项：上下各有 [EDGE_ROWS] 格空白，最上面露出第几格，中间就是第几项；滚到一半时按离得近的算 */
private fun LazyListState.selected(): Int {
    val row = layoutInfo.visibleItemsInfo.firstOrNull()?.size ?: return firstVisibleItemIndex
    return firstVisibleItemIndex + if (firstVisibleItemScrollOffset * 2 > row) 1 else 0
}

private fun dayLabel(day: LocalDate, today: LocalDate): String {
    val weekday = WEEKDAYS[day.dayOfWeek.value - 1]
    return when {
        day == today -> "今天"
        day.year == today.year -> "${day.monthValue}月${day.dayOfMonth}日 $weekday"
        else -> "${day.year}年${day.monthValue}月${day.dayOfMonth}日 $weekday"
    }
}

private fun twoDigits(value: Int): String = value.toString().padStart(2, '0')

private const val HOURS = 24
private const val MINUTES = 60
