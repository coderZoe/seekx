package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListLayoutInfo
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.coderzoe.seekx.data.LevelRange
import com.coderzoe.seekx.data.MemberLevels
import com.coderzoe.seekx.data.Settings
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.distinctUntilChanged

/** 楼层作者的等级：[of] 读查到的等级（是状态，查到时跟着重画），[show] 在楼层列表显示期间一直挂着，ranges 是屏幕上的和快要看到的作者；shown 是设置里的"楼层作者的等级"，关着时不查也不显示 */
@Stable
internal class AuthorLevels(private val known: State<Map<Long, Int>>, private val levels: MemberLevels, private val shown: Boolean) {
    /** 这个人的等级，查到了才有；设置里关掉了等级时一律为 null */
    fun of(uid: Long): Int? = if (shown) known.value[uid] else null

    /** 按屏幕上的楼层查等级；设置里关掉了等级时不查 */
    suspend fun show(ranges: Flow<LevelRange>): Nothing = if (shown) levels.show(ranges) else awaitCancellation()
}

/** 照设置里的"楼层作者的等级"开着还是关着 */
@Composable
internal fun rememberAuthorLevels(levels: MemberLevels, settings: Settings): AuthorLevels {
    val known = levels.known.collectAsStateWithLifecycle()
    val shown by settings.showLevels.collectAsStateWithLifecycle()
    return remember(known, shown) { AuthorLevels(known, levels, shown) }
}

/** 把屏幕上和下面 [LEVEL_LOOKAHEAD_FLOORS] 层的楼层作者交给 levels 查等级，滑动中等范围稳定 [LEVEL_SETTLE_MS] 才换 */
@OptIn(FlowPreview::class)
@Composable
internal fun ShowAuthorLevels(listState: LazyListState, rows: List<PostRow>, levels: AuthorLevels) {
    val currentRows by rememberUpdatedState(rows)
    LaunchedEffect(listState, levels) {
        val ranges = snapshotFlow { authorsAround(listState.layoutInfo, currentRows) }
            .distinctUntilChanged()
            .debounce { if (listState.isScrollInProgress) LEVEL_SETTLE_MS else 0 }
        levels.show(ranges)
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
