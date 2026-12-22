package com.coderzoe.seekx.feature.post

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListLayoutInfo
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.BlockList
import com.coderzoe.seekx.data.LevelRange
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.ButtonPress
import com.coderzoe.seekx.ui.ContentBlock
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.ListEnd
import com.coderzoe.seekx.ui.ListLoading
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.ProgressNote
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.ReplyMarks
import com.coderzoe.seekx.ui.Signature
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.StatusAction
import com.coderzoe.seekx.ui.StatusView
import com.coderzoe.seekx.ui.ValueSlider
import kotlin.math.roundToInt
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch

private const val FLASH_HOLD_MS = 400
private const val FLASH_FADE_MS = 1000
private val LIST_END_SPACE = 96.dp
private val REPLY_BUTTON_SIZE = 46.dp
private val REPLY_BUTTON_SHAPE = RoundedCornerShape(16.dp)
private val REPLY_BUTTON_ELEVATION = 6.dp

/** 底部浮着的楼层指示和回复按钮离列表底边多远 */
private val CONTROL_MARGIN = 16.dp

/** 底部浮着的楼层指示和回复按钮最高到哪：到回复按钮的顶上，页面的提示排在它上面 */
internal val FLOOR_CONTROLS_HEIGHT = CONTROL_MARGIN + REPLY_BUTTON_SIZE

/** 第一次加载时画的占位楼层，每层几行正文、每行多长，列表只会画出屏幕放得下的那几层 */
private val FLOOR_BONES = listOf(
    listOf(1f, 1f, 1f, 0.62f),
    listOf(1f, 0.78f),
    listOf(1f, 0.4f),
    listOf(1f, 1f, 0.55f),
    listOf(0.7f),
    listOf(1f, 0.86f),
)

private data class PageDemand(val previous: Boolean, val next: Boolean)

/** 跳转到达后楼层闪一下。透明度在绘制时读取，动画期间不触发重组 */
@Stable
private class FloorFlash {
    var floor by mutableStateOf<Int?>(null)
        private set
    val alpha = Animatable(0f)

    suspend fun play(target: Int) {
        floor = target
        alpha.snapTo(1f)
        alpha.animateTo(0f, tween(FLASH_FADE_MS, delayMillis = FLASH_HOLD_MS))
        floor = null
    }
}

/** 楼层列表滚到了哪：listState 是列表本身的，topFloor 是屏幕最上面那一行属于哪一层 */
@Stable
internal class FloorListState(val listState: LazyListState) {
    internal var positions by mutableStateOf(IntArray(0))

    val topFloor: Int get() = positions.getOrElse(listState.firstVisibleItemIndex) { 0 }
}

@Composable
internal fun rememberFloorListState(): FloorListState {
    val listState = rememberLazyListState()
    return remember(listState) { FloorListState(listState) }
}

/** 楼层列表：连续滑动，接近两端时取相邻的页，下方悬浮楼层位置；列表移到某一层或回到最上面都在这里做（[PostFeed.jump]） */
@Composable
internal fun FloorList(
    feed: PostFeed,
    actions: FloorActions?,
    context: ContentContext,
    state: FloorListState,
    blocks: BlockList,
    onlyOp: OnlyOp,
    levels: AuthorLevels,
    signatures: Boolean,
    folding: Boolean,
    riskAlert: String?,
    onDismissRiskAlert: () -> Unit,
    onCompose: (() -> Unit)?,
    onOpenImage: (floor: Int, url: String) -> Unit,
    onFloorsSeen: (List<Comment>) -> Unit,
    bottomSpace: Dp,
) {
    val content = feed.content
    val listState = state.listState
    val visibility = remember(blocks, folding, content.unfolded) { FloorVisibility(blocks, folding, content.unfolded) }
    val rows = remember(content, visibility, onlyOp.on, onlyOp.switching, riskAlert, signatures) { buildRows(content, visibility, onlyOp.on, onlyOp.switching, riskAlert, signatures) }
    val positions = remember(rows) { floorPositions(rows) }
    SideEffect { state.positions = positions }
    KeepPlaceOnPrepend(listState, rows, content.firstPage, content.lastPage)
    ShowAuthorLevels(listState, rows, levels)
    ReportSeenFloors(listState, rows, onFloorsSeen)
    val flash = remember { FloorFlash() }
    val scope = rememberCoroutineScope()
    val jump = feed.jump

    Box(Modifier.fillMaxSize()) {
        LazyColumn(state = listState, modifier = Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = bottomSpace)) {
            items(rows, key = { it.key }, contentType = { it.contentType }) { row ->
                when (row) {
                    is FloorRow -> FloorRowView(row, actions, context, levels, flash, feed::toggleReplies, feed::toggleFolded, feed::loadNext, onDismissRiskAlert, onOpenImage)
                    is PostRow.Title -> PostTitle(row)
                    PostRow.HotTitle -> HotTitle()
                    is PostRow.AllTitle -> AllTitle(row.text, row.count)
                    PostRow.PreviousPages -> PreviousStatus(feed.previousError, feed::retryPrevious)
                    PostRow.Switching -> Skeleton { Column(Modifier.padding(horizontal = 16.dp)) { FLOOR_BONES.forEach { FloorBone(it, withActions = actions != null) } } }
                    PostRow.End -> if (onlyOp.on) {
                        OpEndStatus(feed.error, feed.loading, onlyOp.paused, content, feed::retry, onlyOp::searchOn, feed::reloadEnd)
                    } else {
                        EndStatus(feed.error, feed.loading, content.hasMoreAfter, feed::retry, feed::reloadEnd)
                    }
                }
            }
        }
        Column(
            Modifier.align(Alignment.BottomCenter).padding(bottom = CONTROL_MARGIN),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            JumpPill(feed.pendingFloor)
            FloorPill(listState, positions, content.floorCount, content.pageCount, jumpable = !onlyOp.on, onJump = feed::jumpTo)
        }
        if (onCompose != null) {
            ReplyButton(onCompose, Modifier.align(Alignment.BottomEnd).padding(CONTROL_MARGIN))
        }
    }

    LaunchedEffect(listState, feed) {
        snapshotFlow {
            val info = listState.layoutInfo
            val held = onlyOp.paused || onlyOp.switching
            val first = info.visibleItemsInfo.firstOrNull()?.index ?: 0
            val last = info.visibleItemsInfo.lastOrNull()?.index ?: 0
            PageDemand(
                previous = !held && feed.canLoadPrevious && first <= FLOOR_LOAD_THRESHOLD,
                next = !held && feed.canLoadNext && last >= info.totalItemsCount - FLOOR_LOAD_THRESHOLD,
            )
        }.collect { demand ->
            if (demand.next) feed.loadNext()
            if (demand.previous) feed.loadPrevious()
        }
    }

    LaunchedEffect(jump) {
        if (jump == null) return@LaunchedEffect
        try {
            val floor = jump.floor
            if (floor == null) {
                listState.scrollToItem(0)
            } else {
                val target = FloorId(floor, hot = false)
                val index = rows.indexOfFirst { it is FloorRow && it.opensFloor && it.id == target }
                if (index >= 0) listState.animateScrollToItem(index)
                scope.launch { flash.play(floor) }
            }
        } finally {
            // 手指碰到屏幕会打断滚动，后面的不再做，但这一次也算移完了：不告诉 feed，它会一直当成还在移，不再取相邻的页
            feed.onJumpHandled(jump)
        }
    }
}

/** 往上接了前面的页时，让屏幕上第一个楼层的行停在原来的位置 */
@Composable
private fun KeepPlaceOnPrepend(listState: LazyListState, rows: List<PostRow>, firstPage: Int, lastPage: Int) {
    val shown = remember { ShownRange() }
    SideEffect {
        val before = shown.rows
        if (before != null && firstPage < shown.firstPage && lastPage == shown.lastPage) {
            val anchor = listState.layoutInfo.visibleItemsInfo.firstOrNull { before.getOrNull(it.index) is FloorRow }
            val index = anchor?.let { item -> rows.indexOfFirst { it.key == before[item.index].key } } ?: -1
            if (anchor != null && index >= 0) listState.requestScrollToItem(index, -anchor.offset)
        }
        shown.rows = rows
        shown.firstPage = firstPage
        shown.lastPage = lastPage
    }
}

/** 把屏幕上和下面 [LEVEL_LOOKAHEAD_FLOORS] 层的楼层作者交给 levels 查等级，滑动中等范围稳定 [LEVEL_SETTLE_MS] 才换 */
@OptIn(FlowPreview::class)
@Composable
private fun ShowAuthorLevels(listState: LazyListState, rows: List<PostRow>, levels: AuthorLevels) {
    val currentRows by rememberUpdatedState(rows)
    LaunchedEffect(listState, levels) {
        val ranges = snapshotFlow { authorsAround(listState.layoutInfo, currentRows) }
            .distinctUntilChanged()
            .debounce { if (listState.isScrollInProgress) LEVEL_SETTLE_MS else 0 }
        levels.show(ranges)
    }
}

/** 屏幕上出现的楼层，每变一次交给 onSeen 一次，楼层的任何一行在屏幕上就算出现了 */
@Composable
private fun ReportSeenFloors(listState: LazyListState, rows: List<PostRow>, onSeen: (List<Comment>) -> Unit) {
    val floors = remember(rows) { rows.filterIsInstance<FloorRow.Head>().associate { it.id to it.comment } }
    val currentRows by rememberUpdatedState(rows)
    val currentFloors by rememberUpdatedState(floors)
    val report by rememberUpdatedState(onSeen)
    LaunchedEffect(listState) {
        snapshotFlow { listState.layoutInfo.visibleItemsInfo.mapNotNullTo(LinkedHashSet()) { (currentRows.getOrNull(it.index) as? FloorRow)?.id } }
            .distinctUntilChanged()
            .collect { ids -> report(ids.mapNotNull(currentFloors::get)) }
    }
}

/** 屏幕上的楼层作者，和下面 [LEVEL_LOOKAHEAD_FLOORS] 层的作者，各自从上到下，同一个人只算一次 */
private fun authorsAround(info: LazyListLayoutInfo, rows: List<PostRow>): LevelRange {
    val visible = info.visibleItemsInfo
    if (visible.isEmpty()) return LevelRange(emptyList(), emptyList())
    fun authors(indices: Sequence<Int>) = indices.mapNotNull { (rows.getOrNull(it) as? FloorRow.Head)?.comment?.author?.user?.uid }.distinct().toList()
    val onScreen = authors((visible.first().index..visible.last().index).asSequence())
    val below = (visible.last().index + 1 until rows.size).asSequence().filter { rows[it] is FloorRow.Head }.take(LEVEL_LOOKAHEAD_FLOORS)
    return LevelRange(onScreen, authors(below) - onScreen.toSet())
}

/** 上一次画出来的行和页的范围，[KeepPlaceOnPrepend] 用来和新的比 */
private class ShownRange {
    var rows: List<PostRow>? = null
    var firstPage = 0
    var lastPage = 0
}

/** 一层楼里的一行：onToggleReplies 展开或收起回复，onFindMore 在回复里找不到被回复的楼层时往后取，onOpenImage 点了正文里的图片 */
@Composable
private fun FloorRowView(
    row: FloorRow,
    actions: FloorActions?,
    context: ContentContext,
    levels: AuthorLevels,
    flash: FloorFlash,
    onToggleReplies: (FloorId) -> Unit,
    onToggleFolded: (floor: Int) -> Unit,
    onFindMore: () -> Unit,
    onDismissRiskAlert: () -> Unit,
    onOpenImage: (floor: Int, url: String) -> Unit,
) {
    val flashColor = MaterialTheme.colorScheme.tertiaryContainer
    Column(Modifier.fillMaxWidth().flashing(row.id, flash, flashColor)) {
        Column(Modifier.padding(horizontal = 16.dp)) {
            when (row) {
                is FloorRow.Head -> FloorHead(row.comment, context, hot = row.id.hot && row.comment.hot, levels)
                is FloorRow.Folded -> FoldedFloor(row) { onToggleFolded(row.id.floor) }
                is FloorRow.Content -> {
                    val openImage by rememberUpdatedState(onOpenImage)
                    val floorContext = remember(context, row.id.floor) { context.copy(openImage = { url -> openImage(row.id.floor, url) }) }
                    ContentBlock(row.block, floorContext, row.first, row.last, row.targets)
                }
                is FloorRow.Marks -> ReplyMarks(row.targets, context, trimTop = row.first)
                is FloorRow.RiskAlert -> RiskAlertCard(row.text, onDismissRiskAlert)
                is FloorRow.Signature -> Signature(row.inlines, context)
                is FloorRow.Foot -> FloorFoot(row, actions) { onToggleReplies(row.id) }
                is FloorRow.Replies -> ReplyList(row, context, onFindMore = onFindMore) { onToggleReplies(row.id) }
            }
        }
        if (row.divider) FloorDivider()
    }
}

private fun Modifier.flashing(id: FloorId, flash: FloorFlash, color: Color) = drawBehind {
    if (!id.hot && flash.floor == id.floor) drawRect(color, alpha = flash.alpha.value)
}

/** 右下角的回复按钮，样子照组件库的悬浮按钮，按下效果用 app 自己的 */
@Composable
private fun ReplyButton(onClick: () -> Unit, modifier: Modifier) {
    Box(
        modifier
            .minimumInteractiveComponentSize()
            .clickable(interactionSource = null, indication = ButtonPress, role = Role.Button, onClick = onClick)
            .size(REPLY_BUTTON_SIZE)
            .shadow(REPLY_BUTTON_ELEVATION, REPLY_BUTTON_SHAPE)
            .background(MaterialTheme.colorScheme.primaryContainer, REPLY_BUTTON_SHAPE),
        contentAlignment = Alignment.Center,
    ) {
        Icon(painterResource(UiR.drawable.ic_reply), contentDescription = "回复帖子", tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(20.dp))
    }
}

/** 取跳转目标所在的页时显示正在跳到第 pending 层，没在跳时什么也不画 */
@Composable
private fun JumpPill(pending: Int?) {
    if (pending == null) return
    Pill("正在跳到 #$pending…", enabled = false) {}
}

/** 看到的楼层 / 总楼层，看到的楼层以屏幕最下面的一行为准，点击选择要跳到的楼层 */
@Composable
private fun FloorPill(listState: LazyListState, positions: IntArray, total: Int?, pageCount: Int, jumpable: Boolean, onJump: (Int) -> Unit) {
    val current by remember(positions) {
        derivedStateOf {
            val lastVisible = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            positions.getOrElse(lastVisible) { 0 }
        }
    }
    var choosing by remember { mutableStateOf(false) }
    Pill(if (total == null) "#$current" else "$current / $total", enabled = jumpable) { choosing = true }
    if (choosing) {
        FloorPicker(
            current = current,
            total = total ?: NodeSeek.lastFloorOfPage(pageCount),
            onDismiss = { choosing = false },
            onConfirm = onJump,
        )
    }
}

@Composable
private fun FloorPicker(current: Int, total: Int, onDismiss: () -> Unit, onConfirm: (Int) -> Unit) {
    var floor by remember { mutableFloatStateOf(current.toFloat()) }
    Alert(
        onDismiss = onDismiss,
        title = "跳到 #${floor.roundToInt()}",
        actions = listOf(DialogAction("取消") {}, DialogAction("跳转") { onConfirm(floor.roundToInt()) }),
    ) {
        ValueSlider(value = floor, onValueChange = { floor = it }, valueRange = 0f..total.toFloat())
    }
}

@Composable
private fun Pill(text: String, enabled: Boolean = true, onClick: () -> Unit) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelLarge,
        color = MaterialTheme.colorScheme.primary,
        modifier = Modifier
            .minimumInteractiveComponentSize()
            .clickable(enabled = enabled, interactionSource = null, indication = ButtonPress, role = Role.Button, onClick = onClick)
            .shadow(4.dp, CircleShape)
            .background(MaterialTheme.colorScheme.surfaceContainerHighest, CircleShape)
            .padding(horizontal = 16.dp, vertical = 8.dp),
    )
}

/** 列表最上面：前面还有页时显示正在加载，没取到时写原因、能重试 */
@Composable
private fun PreviousStatus(error: LoadError?, onRetry: () -> Unit) {
    Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
        if (error == null) ListLoading() else ListNote(error.message, action = "重试".takeUnless { error.gone }, onAction = onRetry)
    }
}

/** 列表末尾：加载中、失败，或者到底了。点"已经到底了"重新取最后一页，看有没有新回复 */
@Composable
private fun EndStatus(error: LoadError?, loading: Boolean, hasMoreAfter: Boolean, onRetry: () -> Unit, onReloadEnd: () -> Unit) {
    Box(Modifier.fillMaxWidth().padding(top = 16.dp, bottom = LIST_END_SPACE), contentAlignment = Alignment.Center) {
        when {
            error != null -> ListNote(error.message, action = "重试".takeUnless { error.gone }, onAction = onRetry)
            loading -> ListLoading()
            !hasMoreAfter -> ListEnd("已经到底了", onClick = onReloadEnd)
        }
    }
}

/** 只看楼主时列表的末尾：往后找时写正在找第几页，停下了写后面还有几页没找和"继续找" */
@Composable
private fun OpEndStatus(
    error: LoadError?,
    loading: Boolean,
    paused: Boolean,
    content: PostContent,
    onRetry: () -> Unit,
    onSearchOn: () -> Unit,
    onReloadEnd: () -> Unit,
) {
    Box(Modifier.fillMaxWidth().padding(top = 16.dp, bottom = LIST_END_SPACE), contentAlignment = Alignment.Center) {
        when {
            error != null -> ListNote(error.message, action = "重试".takeUnless { error.gone }, onAction = onRetry)
            loading -> ProgressNote("正在往后找楼主的回复（第 ${content.lastPage + 1} / ${content.pageCount} 页）")
            paused -> ListNote("后面 ${content.pageCount - content.lastPage} 页还没找", action = "继续找", onAction = onSearchOn)
            !content.hasMoreAfter -> ListEnd("已经到底了", onClick = onReloadEnd)
        }
    }
}

/** 还没有内容时占满页面的状态：正在取时是楼层的占位，帖子不存在时只能返回，网络出错时可以重试 */
@Composable
internal fun PageStatus(
    error: LoadError?,
    loading: Boolean,
    title: String?,
    opensAtStart: Boolean,
    withActions: Boolean,
    onRetry: () -> Unit,
    onBack: () -> Unit,
) {
    when {
        error?.gone == true -> StatusView(
            icon = Icons.Outlined.Delete,
            title = "帖子不存在",
            detail = "可能已被删除，或者你没有查看权限",
            action = StatusAction("返回", onBack),
        )
        error != null -> StatusView(Icons.Outlined.Warning, "加载失败", detail = error.message, action = StatusAction("重试", onRetry))
        loading -> Skeleton {
            LazyColumn(Modifier.fillMaxSize(), userScrollEnabled = false) {
                if (opensAtStart) item { PostTitleBone(title) }
                items(FLOOR_BONES) { FloorBone(it, withActions) }
            }
        }
    }
}

