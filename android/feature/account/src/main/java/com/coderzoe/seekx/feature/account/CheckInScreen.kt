package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.CheckInBoard
import com.coderzoe.seekx.core.CheckInEntry
import com.coderzoe.seekx.core.CheckInKind
import com.coderzoe.seekx.core.CheckInResult
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.Attendance
import com.coderzoe.seekx.data.AutoCheckIn
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.AvatarBone
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.GROUP_CARD_MARGIN
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.GroupRow
import com.coderzoe.seekx.ui.GroupTitle
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.LoadMoreWhenShown
import com.coderzoe.seekx.ui.PagedList
import com.coderzoe.seekx.ui.PagingStatus
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.Segmented
import com.coderzoe.seekx.ui.SettingRow
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.boardPlace
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.noticeTile
import com.coderzoe.seekx.ui.onNoticeTile
import com.coderzoe.seekx.ui.pageWidth
import com.coderzoe.seekx.ui.pagedItems
import com.coderzoe.seekx.ui.rememberNumberWidth
import com.coderzoe.seekx.ui.softButton
import com.coderzoe.seekx.ui.SettingFocus
import com.coderzoe.seekx.ui.SettingFocusRequest
import kotlinx.coroutines.CoroutineScope

private val BOARD_AVATAR = 34.dp
private val BOARD_ROW_PADDING = 16.dp
private val BANNER_SHAPE = RoundedCornerShape(16.dp)

/** 名次格最窄的宽度 */
private val PLACE_MIN_WIDTH = 30.dp

/** 名次数字的字样，量名次格的宽度也用它 */
private val placeStyle: TextStyle
    @Composable get() = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Bold)

/** 排行榜第一页还没到时画几行占位 */
private const val BONE_ROWS = 8

/** 签到的两种，照网页排行榜页上两个按钮的先后：鸡腿 x 5、试试手气 */
private val CHECK_IN_KINDS = listOf(CheckInKind.Fixed, CheckInKind.Random)

/** 签到方式一行的三个选项：手动（null），再是自动签到用的两种 */
private val CHECK_IN_WAYS = listOf(null) + CHECK_IN_KINDS

private const val MANUAL = "手动"

/** 签到页，照网页的排行榜页：上面签到，中间自动签到，下面今日签到鸡腿排行榜 */
@Composable
fun CheckInScreen(forum: Forum, focus: String?, onBack: () -> Unit, onOpenProfile: (uid: Long, name: String?) -> Unit) {
    val vm: CheckInViewModel = viewModel { CheckInViewModel(forum.attendance, forum.actionScope) }
    val board by forum.attendance.board.collectAsStateWithLifecycle()
    val auto by forum.attendance.autoCheckIn.collectAsStateWithLifecycle()
    val state = rememberLazyListState()
    // 名次格的宽度：放得下已经列出的最后一名
    val placeWidth = rememberNumberWidth(vm.list.items.size, placeStyle).coerceAtLeast(PLACE_MIN_WIDTH)

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("签到") },
                navigation = { BackButton(onBack) },
                lined = state.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(vm.toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        SettingFocus(focus?.let(::SettingFocusRequest)) {
            val width = Modifier.pageWidth()
            RefreshBox(refreshing = vm.list.refreshing, onRefresh = { vm.list.refresh(vm.toasts) }, modifier = Modifier.padding(padding).fillMaxSize()) {
                LazyColumn(
                    Modifier.fillMaxSize(),
                    state = state,
                    contentPadding = PaddingValues(top = 2.dp, bottom = 16.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    item(key = "status") { Status(board, vm.checkIn.busy, vm.checkIn::start, width) }
                    auto?.let { item(key = "auto") { WayCard(it, vm::setWay, Modifier.padding(top = 14.dp)) } }
                    item(key = "title") { GroupTitle(NodeSeek.CHECK_IN_BOARD_TITLE) }
                    ranks(vm.list, width, placeWidth, onOpenProfile)
                }
            }
        }
    }
}

/** 签到页的数据：排行榜一页页取，第一页和今天的进度一起取（[Attendance.refreshToday]），签到后重新取第一页 */
internal class CheckInViewModel(private val attendance: Attendance, actionScope: CoroutineScope) : ViewModel() {
    val toasts = ToastState()

    val list = PagedList<CheckInEntry, Int>(viewModelScope, Throwable::userMessage, CheckInEntry::uid) { page ->
        if (page == null) attendance.refreshToday() else attendance.boardPage(page)
    }.apply { loadMore() }

    val checkIn = CheckIn(attendance, actionScope, onDone = list::reload) { toasts.show(it) }

    fun setWay(kind: CheckInKind?) = attendance.setCheckInWay(kind)

}

/** 签到：签上了、站点不让签、没签成的原因都写成一条提示交给 onToast，站点回答了之后调 onDone 重新取 */
@Stable
internal class CheckIn(private val attendance: Attendance, actionScope: CoroutineScope, private val onDone: () -> Unit, private val onToast: (Toast) -> Unit) {
    private val work = Work(actionScope, Throwable::userMessage) { onToast(Toast.failed(it)) }

    val busy: Boolean get() = work.running

    fun start(kind: CheckInKind) = work.start {
        val toast = when (val result = attendance.checkIn(kind)) {
            is CheckInResult.Done -> Toast.done(result.message)
            is CheckInResult.Refused -> Toast.failed(result.reason)
        }
        onToast(toast)
        onDone()
    }
}

/** 最上面一条：还没取到时是占位；签过是蓝色淡底上网页的那句；没签是"今日还未签到"和两个按钮，正在签时按钮转圈 */
@Composable
private fun Status(board: CheckInBoard?, busy: Boolean, onCheckIn: (CheckInKind) -> Unit, modifier: Modifier) {
    val scheme = MaterialTheme.colorScheme
    val gain = board?.myGain
    val order = board?.myOrder
    when {
        board == null -> Skeleton {
            GroupCard(modifier) {
                Box(Modifier.fillMaxWidth().padding(vertical = 18.dp), contentAlignment = Alignment.Center) {
                    TextBone(MaterialTheme.typography.titleSmall, Modifier.fillMaxWidth(0.6f))
                }
            }
        }
        gain != null && order != null -> Box(
            modifier.padding(horizontal = GROUP_CARD_MARGIN).background(scheme.noticeTile, BANNER_SHAPE).padding(horizontal = 16.dp, vertical = 16.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(NodeSeek.checkInSignedText(gain, order), style = MaterialTheme.typography.titleSmall, color = scheme.onNoticeTile, textAlign = TextAlign.Center)
        }
        else -> GroupCard(modifier) {
            Column(Modifier.fillMaxWidth().padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(NodeSeek.CHECK_IN_UNSIGNED, style = MaterialTheme.typography.titleSmall)
                Row(Modifier.fillMaxWidth().padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    CHECK_IN_KINDS.forEach { kind ->
                        CapsuleButton(
                            NodeSeek.checkInKindText(kind),
                            { onCheckIn(kind) },
                            Modifier.weight(1f),
                            size = ButtonSize.Large,
                            look = scheme.softButton,
                            enabled = !busy,
                        )
                    }
                }
            }
        }
    }
}

/** 签到方式一行，和外观一样三选一：手动、鸡腿 x 5、试试手气，后两个是用这种方式自动签到 */
@Composable
private fun WayCard(auto: AutoCheckIn, onWay: (CheckInKind?) -> Unit, modifier: Modifier) {
    GroupCard(modifier) {
        SettingRow("签到方式") {
            Segmented(CHECK_IN_WAYS, auto.kind.takeIf { auto.enabled }, label = { it?.let(NodeSeek::checkInKindText) ?: MANUAL }, onSelect = onWay)
        }
    }
}

/** 排行榜：第一页没到时是占位，出错时写原因能重试，有人时一张卡，最后是加载中、出错或到底了；名次格都是 placeWidth 宽 */
private fun LazyListScope.ranks(list: PagedList<CheckInEntry, Int>, width: Modifier, placeWidth: Dp, onOpenProfile: (Long, String?) -> Unit) {
    when {
        list.waitingFirst -> item(key = "bones") {
            LoadMoreWhenShown(list)
            Skeleton { GroupCard { repeat(BONE_ROWS) { RankBone(placeWidth) } } }
        }
        list.items.isEmpty() -> item(key = "empty") {
            Box(width.padding(top = 24.dp), contentAlignment = Alignment.Center) {
                val error = list.error
                if (error != null) ListNote(error, action = "重试", onAction = list::loadMore) else ListNote("今天还没有人签到")
            }
        }
        else -> {
            pagedItems(list, list.items, key = CheckInEntry::uid) { index, entry ->
                RankRow(index + 1, entry, placeWidth, first = index == 0, last = index == list.items.lastIndex) { onOpenProfile(entry.uid, entry.name) }
            }
            item(key = "footer") { PagingStatus(list, width.padding(vertical = 12.dp)) }
        }
    }
}

/** 排行榜的一行：名次（前三名带颜色）、头像、名字、鸡腿数，一行行接成一张卡（[GroupRow]），点了进这个人的主页 */
@Composable
private fun RankRow(place: Int, entry: CheckInEntry, placeWidth: Dp, first: Boolean, last: Boolean, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    GroupRow(first, last, dividerStart = BOARD_ROW_PADDING + placeWidth + 12.dp + BOARD_AVATAR + 12.dp, onClick = onClick) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = BOARD_ROW_PADDING, vertical = 9.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                "$place",
                style = placeStyle,
                color = scheme.boardPlace(place),
                textAlign = TextAlign.Center,
                modifier = Modifier.width(placeWidth),
            )
            Avatar(entry.uid, BOARD_AVATAR)
            Text(nameOrUid(entry.name, entry.uid), style = MaterialTheme.typography.bodyLarge, maxLines = 1, modifier = Modifier.weight(1f))
            Text("${entry.gain}", style = MaterialTheme.typography.titleSmall, color = scheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun RankBone(placeWidth: Dp) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = BOARD_ROW_PADDING, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        TextBone(MaterialTheme.typography.titleSmall, Modifier.width(placeWidth))
        AvatarBone(BOARD_AVATAR)
        TextBone(MaterialTheme.typography.bodyLarge, Modifier.fillMaxWidth(0.4f))
    }
}
