package com.coderzoe.seekx.feature.home

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.coderzoe.seekx.core.PostSummary
import com.coderzoe.seekx.data.Records
import com.coderzoe.seekx.data.Visit
import com.coderzoe.seekx.ui.CommentCount
import com.coderzoe.seekx.ui.Tag
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest

private val PINNED_SHAPE = RoundedCornerShape(12.dp)
internal val PINNED_MARGIN = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 3.dp)
private val DOT_SIZE = 5.dp
private val DOT_GAP = 5.dp

/** 轮播首尾相接：页数取得很大，从中间开始，第 n 页显示第 n % 帖子数 个 */
private const val LOOP_PAGES = 100_000

/** 自动换下一个时滑过去的样子 */
private val ROTATE_SPEC = tween<Float>(durationMillis = 320, easing = FastOutSlowInEasing)

/** 一条置顶帖的细长条，点一下打开。置顶帖不能左滑屏蔽，不想看置顶用设置里的开关 */
@Composable
internal fun PinnedStrip(post: PostSummary, seen: Boolean, onOpen: () -> Unit, modifier: Modifier = Modifier) {
    PinnedCard(modifier) { PinnedContent(post, seen, Modifier.clickable(onClick = onOpen)) }
}

/** 首页、分区第一页最上面的轮播置顶：和置顶细条一样的一条，下面一排小圆点；左右滑换一个、首尾相接，不碰它时每 [ROTATE_INTERVAL_MS] 自动换下一个，按着、拖着、不在屏幕上（active 为 false）或页面不在前台时不换；只有一个时是普通的置顶细条，点一下打开正显示的帖子 */
@Composable
internal fun RotatingPinned(
    posts: List<PostSummary>,
    marked: Records<Long, Visit>,
    active: Boolean,
    onOpenPost: (PostSummary) -> Unit,
    modifier: Modifier = Modifier,
) {
    val count = posts.size
    if (count == 1) {
        val post = posts.single()
        PinnedStrip(post, post.id in marked, { onOpenPost(post) }, modifier)
        return
    }
    key(count) {
        val pager = rememberPagerState(initialPage = LOOP_PAGES / 2 - LOOP_PAGES / 2 % count) { LOOP_PAGES }
        var touching by remember { mutableStateOf(false) }
        PinnedCard(modifier) {
            Column {
                HorizontalPager(
                    state = pager,
                    modifier = Modifier.fillMaxWidth().pointerInput(Unit) {
                        awaitEachGesture {
                            awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                            touching = true
                            do {
                                val event = awaitPointerEvent(PointerEventPass.Initial)
                            } while (event.changes.any { it.pressed })
                            touching = false
                        }
                    },
                ) { page ->
                    val post = posts[page % count]
                    PinnedContent(post, post.id in marked, Modifier.clickable { onOpenPost(post) }, bottom = 7.dp)
                }
                Dots(count, pager.currentPage % count, Modifier.align(Alignment.CenterHorizontally).padding(bottom = 7.dp))
            }
        }
        val lifecycle = LocalLifecycleOwner.current.lifecycle
        LaunchedEffect(pager, active, lifecycle) {
            if (!active) return@LaunchedEffect
            lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
                snapshotFlow { touching }.collectLatest { held ->
                    if (held) return@collectLatest
                    while (true) {
                        delay(ROTATE_INTERVAL_MS)
                        pager.animateScrollToPage(pager.currentPage + 1, animationSpec = ROTATE_SPEC)
                    }
                }
            }
        }
    }
}

/** 置顶的外框：圆角的浅灰底，和帖子卡片同一种底色 */
@Composable
private fun PinnedCard(modifier: Modifier, content: @Composable () -> Unit) {
    Box(modifier.clip(PINNED_SHAPE).background(MaterialTheme.colorScheme.surfaceContainerLow)) { content() }
}

/** 置顶细条里的一行：置顶标签、标题、回复数。精品、只读、等级不放在标题旁边，点进帖子里看 */
@Composable
private fun PinnedContent(post: PostSummary, seen: Boolean, modifier: Modifier, bottom: Dp = 10.dp) {
    Row(
        modifier.fillMaxWidth().padding(start = 12.dp, top = 10.dp, end = 12.dp, bottom = bottom),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Tag("置顶")
        Spacer(Modifier.width(8.dp))
        Text(
            text = post.title,
            style = MaterialTheme.typography.bodyMedium,
            color = titleColor(seen),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        Spacer(Modifier.width(8.dp))
        CommentCount(post.comments)
    }
}

/** 一排小圆点，一个点一个帖子，正显示的那个是主色 */
@Composable
private fun Dots(count: Int, current: Int, modifier: Modifier) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(DOT_GAP)) {
        repeat(count) { index ->
            val color by animateColorAsState(
                if (index == current) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant,
                label = "dot",
            )
            Box(Modifier.size(DOT_SIZE).clip(CircleShape).background(color))
        }
    }
}
