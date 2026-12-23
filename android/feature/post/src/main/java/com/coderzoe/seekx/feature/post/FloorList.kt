package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Dp
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.data.BlockList
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.Skeleton
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch

private data class PageDemand(val previous: Boolean, val next: Boolean)

/** 楼层列表滚到了哪：listState 是列表本身的，rows 是列表现在的每一行，只在用的时候读 */
@Stable
internal class FloorListState(val listState: LazyListState) {
    internal var rows: List<PostRow> = emptyList()

    /**
     * 现在看的那一层：屏幕最上面那一行往下的第一层，下面没有楼层时是上面最近的一层，热门回复不算；
     * 帖子的标题还在屏幕上、或者列表里没有楼层时为 null，表示停在帖子开头
     */
    val viewedFloor: Int?
        get() {
            val top = listState.firstVisibleItemIndex
            if (rows.getOrNull(top) is PostRow.Title) return null
            val floor = { index: Int -> (rows[index] as? FloorRow)?.id?.takeIf { !it.hot }?.floor }
            return (top until rows.size).firstNotNullOfOrNull(floor) ?: (top - 1 downTo 0).firstNotNullOfOrNull(floor)
        }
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
    SideEffect { state.rows = rows }
    KeepPlaceOnPrepend(listState, rows, content.firstPage, content.lastPage)
    ShowAuthorLevels(listState, rows, levels)
    ReportSeenFloors(listState, rows, onFloorsSeen)
    val flash = remember { FloorFlash() }
    val scope = rememberCoroutineScope()

    Box(Modifier.fillMaxSize()) {
        LazyColumn(state = listState, modifier = Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = bottomSpace)) {
            items(rows, key = { it.key }, contentType = { it.contentType }) { row ->
                when (row) {
                    is FloorRow -> FloorRowView(row, actions, context, levels, flash, feed::toggleReplies, feed::toggleFolded, feed::loadNext, onDismissRiskAlert, onOpenImage)
                    is PostRow.Title -> PostTitle(row)
                    PostRow.HotTitle -> HotTitle()
                    is PostRow.AllTitle -> AllTitle(row.text, row.count)
                    PostRow.PreviousPages -> PreviousStatus(feed.previousError, feed::retryPrevious)
                    PostRow.Switching -> Skeleton { FloorBones(withActions = actions != null) }
                    PostRow.End -> if (onlyOp.on) {
                        OpEndStatus(feed.error, feed.loading, onlyOp.paused, content, feed::retry, onlyOp::searchOn, feed::reloadEnd)
                    } else {
                        EndStatus(feed.error, feed.loading, content.hasMoreAfter, feed::retry, feed::reloadEnd)
                    }
                }
            }
        }
        FloorControls(feed, listState, positions, jumpable = !onlyOp.on, onCompose)
    }

    LoadAdjacentPages(listState, feed, onlyOp)
    MoveToJump(listState, rows, feed, onArrived = { floor -> scope.launch { flash.play(floor) } })
}

/** 滑到离两端不到 [FLOOR_LOAD_THRESHOLD] 行时取相邻的页；只看楼主停下了或者正在切换时不取 */
@Composable
private fun LoadAdjacentPages(listState: LazyListState, feed: PostFeed, onlyOp: OnlyOp) {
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
}

/** 列表移到 [PostFeed.jump] 说的那一层，或者回到最上面；移到一层后交给 onArrived */
@Composable
private fun MoveToJump(listState: LazyListState, rows: List<PostRow>, feed: PostFeed, onArrived: (floor: Int) -> Unit) {
    val jump = feed.jump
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
                onArrived(floor)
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

/** 上一次画出来的行和页的范围，[KeepPlaceOnPrepend] 用来和新的比 */
private class ShownRange {
    var rows: List<PostRow>? = null
    var firstPage = 0
    var lastPage = 0
}
