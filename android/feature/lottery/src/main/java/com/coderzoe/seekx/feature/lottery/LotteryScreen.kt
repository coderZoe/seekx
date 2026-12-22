package com.coderzoe.seekx.feature.lottery

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.outlined.DateRange
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.LotteryDraw
import com.coderzoe.seekx.core.LotteryEntry
import com.coderzoe.seekx.core.LotteryOutcome
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.Lotteries
import com.coderzoe.seekx.data.LotteryResult
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.Bone
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.GroupRow
import com.coderzoe.seekx.ui.GroupTitle
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.Tag
import com.coderzoe.seekx.ui.TagSize
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.awardTile
import com.coderzoe.seekx.ui.fill
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.lotteryRank
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.onAwardTile
import com.coderzoe.seekx.ui.pageWidth
import com.coderzoe.seekx.ui.rememberCopyText
import com.coderzoe.seekx.ui.rememberNumberWidth
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

private val AVATAR_SIZE = 36.dp
private val ROW_MIN_HEIGHT = 56.dp
private val WAITING_ICON_SIZE = 36.dp
private const val BONE_ROWS = 4

/** 名次格最窄的宽度，名次只有一位时也留这么宽 */
private val RANK_MIN_WIDTH = 20.dp

/** 名字、"(重复)"、"我"和楼号之间的空 */
private val NAME_GAP = 6.dp

/** 名次数字的字样，量名次格的宽度也用它 */
private val rankStyle: TextStyle
    @Composable get() = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold)

/** 开奖页，照网页开奖页：上面是抽奖信息，没到时间写 [NodeSeek.LOTTERY_WAITING]，到了时间在手机上算出中奖名单 */
@Composable
fun LotteryScreen(forum: Forum, draw: LotteryDraw, onBack: () -> Unit, onOpenPost: (PostTarget) -> Unit) {
    val vm: LotteryViewModel = viewModel { LotteryViewModel(forum.lotteries, draw) }
    val copy = rememberCopyText(vm.toasts::show)
    val scheme = MaterialTheme.colorScheme
    val rankWidth = rememberNumberWidth(draw.count, rankStyle).coerceAtLeast(RANK_MIN_WIDTH)
    val listState = rememberLazyListState()
    Scaffold(
        topBar = {
            TopBar(title = { Text("抽奖") }, navigation = { BackButton(onBack) }, lined = listState.canScrollBackward, color = scheme.groupedBackground)
        },
        snackbarHost = { ToastHost(vm.toasts) },
        containerColor = scheme.groupedBackground,
    ) { padding ->
        LazyColumn(
            Modifier.padding(padding).fillMaxSize(),
            state = listState,
            contentPadding = PaddingValues(bottom = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            item { GroupTitle("抽奖信息") }
            item { DrawInfo(draw, onOpenPost = { onOpenPost(PostTarget(draw.postId)) }) }
            val state = vm.state
            if (state != LotteryState.Waiting) item { GroupTitle("中奖名单") }
            when (state) {
                LotteryState.Waiting -> item { Waiting(draw) }
                LotteryState.Drawing -> item { DrawingBones(rankWidth) }
                is LotteryState.Failed -> item { Failed(state.message, vm::load) }
                is LotteryState.Drawn -> {
                    winners(state.result, rankWidth) { floor -> onOpenPost(PostTarget(draw.postId, floor = floor)) }
                    item {
                        CapsuleButton(
                            "生成@消息",
                            {
                                val message = NodeSeek.lotteryAtMessage(draw.postId, state.result.entries)
                                if (message == null) vm.toasts.show(Toast.hint("有中奖的人不知道名字，生成不了@消息")) else copy("@消息", message)
                            },
                            Modifier.pageWidth().padding(horizontal = 16.dp).padding(top = 16.dp).fillMaxWidth(),
                            size = ButtonSize.Large,
                        )
                    }
                }
            }
        }
    }
}

/** 抽奖信息，照网页表单的几项，只能看 */
@Composable
private fun DrawInfo(draw: LotteryDraw, onOpenPost: () -> Unit) {
    GroupCard {
        ValueRow("主题帖ID", draw.postId.toString(), onClick = onOpenPost)
        SettingDivider()
        ValueRow("开奖时间", NodeSeek.lotteryTimeText(draw.revealTime))
        SettingDivider()
        ValueRow("奖品数目", draw.count.toString())
        SettingDivider()
        ValueRow("起始楼层", draw.start.toString())
        SettingDivider()
        ValueRow("楼层去重", if (draw.removeDuplicated) "是" else "否")
    }
}

/** 中奖名单：顶上一条写我中没中，下面一行一层，名次格都是 rankWidth 宽。奖品数目写在链接里，可以有几千名，所以一行一项，滑到哪画到哪 */
private fun LazyListScope.winners(result: LotteryResult, rankWidth: Dp, onOpenFloor: (Int) -> Unit) {
    val entries = result.entries
    val row: @Composable (LotteryEntry) -> Unit = { entry ->
        WinnerRow(entry, mine = entry.floor.memberId == result.me, rankWidth) { onOpenFloor(entry.floor.floor) }
    }
    item {
        GroupRow(first = true, last = entries.size <= 1) {
            Outcome(result.outcome)
            entries.firstOrNull()?.let { row(it) }
        }
    }
    items((entries.size - 1).coerceAtLeast(0)) { index ->
        GroupRow(first = false, last = index == entries.size - 2) { row(entries[index + 1]) }
    }
}

/** 名单顶上的一条：我中没中，中了是金色 */
@Composable
private fun Outcome(outcome: LotteryOutcome) {
    val scheme = MaterialTheme.colorScheme
    val won = outcome == LotteryOutcome.Won
    Text(
        outcome.text,
        style = MaterialTheme.typography.titleSmall,
        fontWeight = if (outcome == LotteryOutcome.LoggedOut) FontWeight.Normal else FontWeight.SemiBold,
        color = if (won) scheme.onAwardTile else scheme.onSurfaceVariant,
        textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth().background(if (won) scheme.awardTile else scheme.fill).padding(horizontal = 16.dp, vertical = 14.dp),
    )
}

/** 名单里的一行：名次（重复的没有）、头像、名字、楼号；重复的名字划掉，后面写"(重复)" */
@Composable
private fun WinnerRow(entry: LotteryEntry, mine: Boolean, rankWidth: Dp, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val counted = entry.number != null
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(onClickLabel = "跳到这一层", onClick = onClick)
            .heightIn(min = ROW_MIN_HEIGHT)
            .padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            entry.number?.toString().orEmpty(),
            style = rankStyle,
            color = scheme.lotteryRank,
            textAlign = TextAlign.End,
            modifier = Modifier.width(rankWidth),
        )
        Spacer(Modifier.width(12.dp))
        Avatar(entry.floor.memberId, AVATAR_SIZE)
        Spacer(Modifier.width(12.dp))
        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(NAME_GAP)) {
            Text(
                nameOrUid(entry.floor.name, entry.floor.memberId),
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = if (mine && counted) FontWeight.SemiBold else FontWeight.Normal,
                color = if (counted) scheme.onSurface else scheme.outline,
                textDecoration = if (counted) null else TextDecoration.LineThrough,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false),
            )
            if (!counted) Text("(重复)", style = MaterialTheme.typography.bodySmall, color = scheme.outline)
            if (mine && counted) Tag("我", color = scheme.onPrimaryContainer, background = scheme.primaryContainer, size = TagSize.Compact)
        }
        Spacer(Modifier.width(NAME_GAP))
        Text("${entry.floor.floor}楼", style = MaterialTheme.typography.bodyMedium, color = scheme.primary)
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = scheme.primary)
    }
}

/** 没到开奖时间，照网页写 [NodeSeek.LOTTERY_WAITING]，下面写几点开奖 */
@Composable
private fun Waiting(draw: LotteryDraw) {
    val scheme = MaterialTheme.colorScheme
    Spacer(Modifier.padding(top = 22.dp))
    GroupCard {
        Column(Modifier.fillMaxWidth().padding(vertical = 26.dp, horizontal = 16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Icon(Icons.Outlined.DateRange, contentDescription = null, tint = scheme.primary, modifier = Modifier.size(WAITING_ICON_SIZE))
            Spacer(Modifier.padding(top = 8.dp))
            Text(NodeSeek.LOTTERY_WAITING, style = MaterialTheme.typography.titleMedium)
            Spacer(Modifier.padding(top = 4.dp))
            Text("${NodeSeek.lotteryTimeText(draw.revealTime)} 开奖", style = MaterialTheme.typography.bodyMedium, color = scheme.onSurfaceVariant)
        }
    }
}

/** 正在向站点要楼层、向 drand 要随机数、在手机上算，名单先用灰块占位，名次格和名单一样宽 */
@Composable
private fun DrawingBones(rankWidth: Dp) = Skeleton {
    GroupCard {
        repeat(BONE_ROWS) { index ->
            if (index > 0) HorizontalDivider(Modifier.padding(start = 16.dp), color = MaterialTheme.colorScheme.hairline)
            Row(Modifier.fillMaxWidth().heightIn(min = ROW_MIN_HEIGHT).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                Spacer(Modifier.width(rankWidth + 12.dp))
                Bone(Modifier.size(AVATAR_SIZE), CircleShape)
                Spacer(Modifier.width(12.dp))
                TextBone(MaterialTheme.typography.bodyLarge, Modifier.width(110.dp))
                Spacer(Modifier.weight(1f))
                TextBone(MaterialTheme.typography.bodyMedium, Modifier.width(40.dp))
            }
        }
    }
}

/** 算不出来：站点拒绝时是它的原话，网络问题是 app 统一的说法，下面"重试" */
@Composable
private fun Failed(message: String, onRetry: () -> Unit) {
    GroupCard {
        Column(Modifier.fillMaxWidth().padding(vertical = 20.dp, horizontal = 16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(message, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
            PlainTextButton("重试", onRetry)
        }
    }
}

/** 开奖页走到哪一步 */
internal sealed interface LotteryState {
    data object Waiting : LotteryState
    data object Drawing : LotteryState
    data class Failed(val message: String) : LotteryState
    data class Drawn(val result: LotteryResult) : LotteryState
}

/** 打开时看一次时间：没到开奖时间就停在等待，和网页一样不自己刷新；到了就算名单 */
internal class LotteryViewModel(private val lotteries: Lotteries, private val draw: LotteryDraw) : ViewModel() {
    val toasts = ToastState()

    var state by mutableStateOf<LotteryState>(LotteryState.Waiting)
        private set

    init {
        load()
    }

    fun load() {
        if (!NodeSeek.lotteryRevealed(draw)) {
            state = LotteryState.Waiting
            return
        }
        state = LotteryState.Drawing
        viewModelScope.launch {
            state = try {
                LotteryState.Drawn(lotteries.draw(draw))
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                LotteryState.Failed(e.userMessage())
            }
        }
    }
}
