package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.CoinRecord
import com.coderzoe.seekx.core.StardustKind
import com.coderzoe.seekx.core.StardustRecord
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.Wallet
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.AvatarBone
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.CardAnchor
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.GroupRow
import com.coderzoe.seekx.ui.GroupTitle
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.LoadMoreNearEnd
import com.coderzoe.seekx.ui.LoadMoreWhenShown
import com.coderzoe.seekx.ui.PagedList
import com.coderzoe.seekx.ui.PagingStatus
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.accentTile
import com.coderzoe.seekx.ui.amberAccent
import com.coderzoe.seekx.ui.amount
import com.coderzoe.seekx.ui.clockTime
import com.coderzoe.seekx.ui.dayTitle
import com.coderzoe.seekx.ui.gained
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.openUserOnClick
import com.coderzoe.seekx.ui.pageWidth
import com.coderzoe.seekx.ui.rememberToastState
import java.time.Instant
import java.time.LocalDate

private val RECORD_ICON = 36.dp
private val RECORD_PADDING = 16.dp
private val RECORD_ICON_GAP = 12.dp

/** 同一天两条记录之间的细线从标题开头画起 */
private val RECORD_DIVIDER_START = RECORD_PADDING + RECORD_ICON + RECORD_ICON_GAP

/** 第一页还没到时画几行占位 */
private const val BONE_ROWS = 6

/** 我的鸡腿记录：每条前面是鸡腿图标，标题是站点写的原因，原样显示 */
@Composable
fun CoinRecordsScreen(forum: Forum, onBack: () -> Unit) {
    val vm: CoinRecordsViewModel = viewModel { CoinRecordsViewModel(forum.wallet) }
    val balance by forum.wallet.balance.collectAsStateWithLifecycle()
    val accent = MaterialTheme.colorScheme.amberAccent
    LedgerPage("鸡腿记录", balance?.coin, "个鸡腿", vm.list, CoinRecord::time, CoinRecord::change, onBack) { record ->
        RecordRow(
            icon = { RecordBadge(painterResource(UiR.drawable.ic_chicken), accent) },
            title = record.reason,
            time = record.time,
            change = record.change,
            balance = record.balance,
        )
    }
}

/** 我的星辰记录：有对方时前面是对方的头像，点了弹出用户卡片，没有对方时是星辰图标 */
@Composable
fun StardustRecordsScreen(forum: Forum, onBack: () -> Unit, onOpenUser: (uid: Long, name: String?, anchor: CardAnchor?) -> Unit) {
    val vm: StardustRecordsViewModel = viewModel { StardustRecordsViewModel(forum.wallet) }
    val balance by forum.wallet.balance.collectAsStateWithLifecycle()
    val accent = MaterialTheme.colorScheme.primary
    LedgerPage("星辰记录", balance?.stardust, "个星辰", vm.list, StardustRecord::time, StardustRecord::change, onBack) { record ->
        val peer = record.peer
        RecordRow(
            icon = {
                if (peer == null) {
                    RecordBadge(painterResource(UiR.drawable.ic_stardust), accent)
                } else {
                    Avatar(peer, RECORD_ICON, Modifier.openUserOnClick(peer, null, onOpenUser))
                }
            },
            title = stardustTitle(record),
            time = record.time,
            change = record.change,
            balance = record.balance,
        )
    }
}

internal class CoinRecordsViewModel(wallet: Wallet) : ViewModel() {
    val list = PagedList(viewModelScope, Throwable::userMessage, { record: CoinRecord -> record }, wallet::coins).apply { loadMore() }
}

internal class StardustRecordsViewModel(wallet: Wallet) : ViewModel() {
    val list = PagedList(viewModelScope, Throwable::userMessage, StardustRecord::id, wallet::stardust).apply { loadMore() }
}

private fun stardustTitle(record: StardustRecord): String {
    val peer = record.peer
    return when {
        record.kind != StardustKind.Transfer || peer == null -> record.typeName
        record.change < 0 -> "转账给 uid $peer"
        else -> "收到 uid $peer 的转账"
    }
}

/** 鸡腿和星辰记录共用的页：最上面写现在的数和今天的增减，下面按天分组列出记录 */
@Composable
private fun <T> LedgerPage(
    title: String,
    amount: Int?,
    unit: String,
    list: PagedList<T, *>,
    timeOf: (T) -> Instant?,
    changeOf: (T) -> Int,
    onBack: () -> Unit,
    row: @Composable (T) -> Unit,
) {
    val days = remember(list.items) { groupByDay(list.items, timeOf) }
    val state = rememberLazyListState()
    val toasts = rememberToastState()

    Scaffold(
        topBar = {
            TopBar(
                title = { Text(title) },
                navigation = { BackButton(onBack) },
                lined = state.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        RefreshBox(refreshing = list.refreshing, onRefresh = { list.refresh(toasts) }, modifier = Modifier.padding(padding).fillMaxSize()) {
            LazyColumn(
                Modifier.fillMaxSize(),
                state = state,
                contentPadding = PaddingValues(top = 2.dp, bottom = 16.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                item(key = "sum") { Summary(amount, unit, todayChange(list, days, changeOf)) }
                records(list, days, row)
            }
        }
    }
}

/** 汇总卡下面的内容：第一页没到时是占位，没有内容时是提示，有内容时按天一张卡，最后是加载中、出错或到底了 */
private fun <T> LazyListScope.records(list: PagedList<T, *>, days: List<Day<T>>, row: @Composable (T) -> Unit) {
    val width = Modifier.pageWidth()
    when {
        list.waitingFirst -> item(key = "bones") {
            LoadMoreWhenShown(list)
            Skeleton { GroupCard(Modifier.padding(top = 22.dp)) { repeat(BONE_ROWS) { RecordBone() } } }
        }
        list.items.isEmpty() -> item(key = "empty") {
            Box(width.padding(top = 32.dp), contentAlignment = Alignment.Center) {
                val error = list.error
                if (error != null) ListNote(error, action = "重试", onAction = list::loadMore) else ListNote("还没有记录")
            }
        }
        else -> {
            var before = 0
            days.forEach { day ->
                val offset = before
                before += day.items.size
                item(key = "title-${day.date}") { GroupTitle(day.date?.let { dayTitle(it) }.orEmpty()) }
                itemsIndexed(day.items, key = { index, _ -> "record-${offset + index}" }) { index, record ->
                    LoadMoreNearEnd(list, offset + index, list.items.size)
                    GroupRow(first = index == 0, last = index == day.items.lastIndex, dividerStart = RECORD_DIVIDER_START) { row(record) }
                }
            }
            item(key = "footer") { PagingStatus(list, width.padding(vertical = 12.dp)) }
        }
    }
}

/** 今天的增减，今天的记录还没取全时为 null，今天没有记录时也是 null */
private fun <T> todayChange(list: PagedList<T, *>, days: List<Day<T>>, changeOf: (T) -> Int): Int? {
    val today = LocalDate.now()
    val complete = list.ended || days.any { it.date?.isBefore(today) == true }
    if (!complete) return null
    return days.firstOrNull { it.date == today }?.items?.sumOf(changeOf)
}

/** 最上面的卡：现在的数和单位，右边今天的增减 */
@Composable
private fun Summary(amount: Int?, unit: String, today: Int?) {
    val scheme = MaterialTheme.colorScheme
    GroupCard {
        Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 16.dp), verticalAlignment = Alignment.Bottom) {
            Row(Modifier.weight(1f)) {
                Text(amount?.toString().orEmpty(), style = MaterialTheme.typography.amount, modifier = Modifier.alignByBaseline())
                Spacer(Modifier.width(4.dp))
                Text(unit, style = MaterialTheme.typography.labelLarge, color = scheme.onSurfaceVariant, modifier = Modifier.alignByBaseline())
            }
            today?.let { Text("今天 ${signed(it)}", style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant) }
        }
    }
}

/** 一条记录：左边图标或头像，中间标题和几点几分，右边增减（加的是绿色）和余额 */
@Composable
private fun RecordRow(icon: @Composable () -> Unit, title: String, time: Instant?, change: Int, balance: Int) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier.fillMaxWidth().padding(horizontal = RECORD_PADDING, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(RECORD_ICON_GAP),
    ) {
        icon()
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge)
            time?.let { Text(clockTime(it), style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant) }
        }
        Column(horizontalAlignment = Alignment.End) {
            Text(
                text = signed(change),
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold,
                color = if (change > 0) scheme.gained else scheme.onSurface,
            )
            Text("余额 $balance", style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant)
        }
    }
}

/** 记录前面的圆形图标：图标用 accent，底从它淡化出来 */
@Composable
private fun RecordBadge(icon: Painter, accent: Color) {
    Box(Modifier.size(RECORD_ICON).clip(CircleShape).background(MaterialTheme.colorScheme.accentTile(accent)), contentAlignment = Alignment.Center) {
        Icon(icon, contentDescription = null, tint = accent, modifier = Modifier.size(19.dp))
    }
}

/** 一条记录的占位：圆形图标、两行字、右边的数 */
@Composable
private fun RecordBone() {
    val type = MaterialTheme.typography
    Row(
        Modifier.fillMaxWidth().padding(horizontal = RECORD_PADDING, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(RECORD_ICON_GAP),
    ) {
        AvatarBone(RECORD_ICON)
        Column(Modifier.weight(1f)) {
            TextBone(type.bodyLarge, Modifier.fillMaxWidth(0.55f))
            TextBone(type.bodySmall, Modifier.width(40.dp))
        }
        TextBone(type.titleMedium, Modifier.width(32.dp))
    }
}

/** 带正负号的数，减号用数学减号，和加号一样宽 */
private fun signed(value: Int): String = when {
    value > 0 -> "+$value"
    value < 0 -> "−${-value}"
    else -> "0"
}
