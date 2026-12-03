package com.coderzoe.seekx.feature.post

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Person
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.filterBanner
import com.coderzoe.seekx.ui.onFilterBanner
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/** 只看楼主：从主楼看起，只留楼主的楼层，连着 [OP_SEARCH_PAGES] 页没有楼主的楼层就停下等"继续找"，关掉时回到打开前看的那一层 */
@Stable
internal class OnlyOp(private val feed: PostFeed, private val scope: CoroutineScope) {
    var on by mutableStateOf(false)
        private set

    /** 正在打开或关掉，主楼下面显示占位：至少 [OP_SWITCH_MS]，打开时还要等第 1 页取回来或者取失败 */
    var switching by mutableStateOf(false)
        private set
    private var switchJob: Job? = null

    /** 从哪一页往后算"连着几页没有楼主"：打开时从头算，点"继续找"后从那时取到的最后一页算 */
    private var searchedFrom by mutableIntStateOf(0)
    private var returnFloor: Int? = null

    /** 往后连着 [OP_SEARCH_PAGES] 页都没有楼主的楼层，先停下了 */
    val paused: Boolean
        get() {
            val content = feed.content
            if (!on || !content.hasMoreAfter) return false
            val lastOpPage = content.comments.lastOrNull { it.author.isOp }?.let { NodeSeek.pageOfFloor(it.floor) } ?: 0
            return content.lastPage - maxOf(lastOpPage, searchedFrom) >= OP_SEARCH_PAGES
        }

    /** 打开，from 是现在看的那一层，关掉时回到那里 */
    fun open(from: Int) {
        returnFloor = from
        searchedFrom = 0
        switch {
            on = true
            feed.showStart()
        }
    }

    fun close() {
        val floor = returnFloor
        returnFloor = null
        switch(then = { floor?.let(feed::jumpTo) }) { on = false }
    }

    private fun switch(then: () -> Unit = {}, change: () -> Unit) {
        switchJob?.cancel()
        switching = true
        change()
        switchJob = scope.launch {
            delay(OP_SWITCH_MS)
            snapshotFlow { feed.content.firstPage == 1 || !on || feed.error != null }.first { it }
            switching = false
            then()
        }
    }

    /** 停下以后接着往后找 [OP_SEARCH_PAGES] 页 */
    fun searchOn() {
        searchedFrom = feed.content.lastPage
    }
}

/** 只看楼主时顶栏下面的一条提示，点右边的叉退出；打开和退出的加载期间前面的小人换成小转圈 */
@Composable
internal fun OnlyOpBanner(onlyOp: OnlyOp) {
    AnimatedVisibility(onlyOp.on || onlyOp.switching, enter = expandVertically(BANNER_MOTION), exit = shrinkVertically(BANNER_MOTION)) {
        BannerRow(loading = onlyOp.switching, onExit = onlyOp::close)
    }
}

@Composable
private fun BannerRow(loading: Boolean, onExit: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val closeAlpha by animateFloatAsState(if (loading) 0f else 1f, tween(CLOSE_FADE_MS), label = "close")
    Row(
        Modifier.fillMaxWidth().background(scheme.filterBanner).padding(start = 16.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(BANNER_ICON), contentAlignment = Alignment.Center) {
            if (loading) {
                ArcSpinner(BANNER_SPINNER, scheme.onFilterBanner)
            } else {
                Icon(Icons.Filled.Person, contentDescription = null, tint = scheme.onFilterBanner, modifier = Modifier.size(BANNER_ICON))
            }
        }
        Spacer(Modifier.width(6.dp))
        Text("只看楼主", style = MaterialTheme.typography.bodyMedium, color = scheme.onFilterBanner, modifier = Modifier.weight(1f))
        PlainIconButton(onClick = onExit, enabled = !loading, modifier = Modifier.size(36.dp).alpha(closeAlpha)) {
            Icon(Icons.Filled.Close, contentDescription = "退出只看楼主", tint = scheme.onSurfaceVariant, modifier = Modifier.size(16.dp))
        }
    }
}

private val BANNER_ICON = 16.dp
private val BANNER_SPINNER = 14.dp
private const val CLOSE_FADE_MS = 150

/** 提示条展开、收起：0.2 秒，先快后慢 */
private val BANNER_MOTION = tween<IntSize>(200, easing = CubicBezierEasing(0.2f, 0f, 0f, 1f))

/** 这层楼在只看楼主时显示不显示：只显示楼主的 */
internal fun Comment.shownWhen(onlyOp: Boolean): Boolean = !onlyOp || author.isOp
