package com.coderzoe.seekx.feature.home

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.layoutId
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.PostSummary
import com.coderzoe.seekx.data.BlockedPosts
import com.coderzoe.seekx.data.PostFilter
import com.coderzoe.seekx.data.Records
import com.coderzoe.seekx.data.Visit
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.AvatarBone
import com.coderzoe.seekx.ui.AwardTag
import com.coderzoe.seekx.ui.CommentCount
import com.coderzoe.seekx.ui.LoadMoreWhenShown
import com.coderzoe.seekx.ui.MetaText
import com.coderzoe.seekx.ui.PagedList
import com.coderzoe.seekx.ui.PagingStatus
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.ReadLimitTag
import com.coderzoe.seekx.ui.ReadOnlyTag
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.StatusAction
import com.coderzoe.seekx.ui.StatusView
import com.coderzoe.seekx.ui.SwipeAction
import com.coderzoe.seekx.ui.Tag
import com.coderzoe.seekx.ui.TagBone
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.ViewCount
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.destructiveTile
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.pagedItems
import com.coderzoe.seekx.ui.relativeTime
import com.coderzoe.seekx.ui.rememberSwipeGroup
import com.coderzoe.seekx.ui.swipeGroup
import com.coderzoe.seekx.ui.visitedTitle
import kotlin.math.min
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.collectLatest

private val CARD_SHAPE = RoundedCornerShape(14.dp)
private val CARD_MARGIN = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 4.dp)
private const val ROTATING_KEY = "rotating"

/** 左滑露出的"屏蔽"有多宽，宽一些按钮离屏幕右边远，好点 */
private val BLOCK_WIDTH = 124.dp
private val CARD_AVATAR = 22.dp
private val AUTHOR_GAP = 6.dp

/** 占位卡片标题第二行的长度 */
private const val TITLE_TAIL = 0.56f

/** 第一次加载时画的占位卡片数，列表只会画出屏幕放得下的那几张 */
private const val BONE_CARDS = 10

/** 帖子列表滚到了哪：在看的东西（分区、排序、搜索词这些）一种一个，换了就从顶部开始；页面重建后还在原处 */
@Composable
internal fun rememberPostListState(vararg viewing: Any?): LazyListState =
    rememberSaveable(*viewing, saver = LazyListState.Saver) { LazyListState() }

/** 从列表的卡片打开帖子：带上标题和评论数，帖子页先显示着 */
internal fun PostSummary.target() = PostTarget(id, title, commentCount = comments)

/** 左滑屏蔽一个帖子：记进屏蔽的帖子，列表里就不再显示，提示一声、能撤销 */
internal fun blockPost(blockedPosts: BlockedPosts, post: PostSummary, toasts: ToastState) {
    blockedPosts.block(post)
    toasts.show(Toast.done("已屏蔽这个帖子") { blockedPosts.unblock(post.id) })
}

/** refreshes 发出时（又点了底部栏的这一格）先回到列表顶部，再调 onRefresh；往回滚的途中手指碰到屏幕，这一次就停下，不刷新 */
@Composable
internal fun RefreshOnReselect(listState: LazyListState, refreshes: Flow<Unit>, onRefresh: () -> Unit) {
    val refresh by rememberUpdatedState(onRefresh)
    LaunchedEffect(listState, refreshes) {
        // 滚动被手指打断时抛取消，用 collectLatest 只停这一次，下次再点照样有反应
        refreshes.collectLatest {
            listState.scrollToTop()
            refresh()
        }
    }
}

/** 连续滑动的帖子列表：最上面是轮播置顶，下面是按 filter 显示的帖子，普通帖子能左滑屏蔽；highlight 是搜索的词，标题里的这些词用主题色标出来 */
@Composable
internal fun PostList(
    posts: PagedList<PostSummary, Int>,
    rotating: List<PostSummary>,
    filter: PostFilter,
    listState: LazyListState,
    marked: Records<Long, Visit>,
    onOpenPost: (PostSummary) -> Unit,
    onBlock: (PostSummary) -> Unit,
    highlight: String? = null,
) {
    val shown = remember(posts.items, filter) { posts.items.filter(filter::shows) }
    val shownRotating = remember(rotating, filter) { rotating.filter(filter::showsRotating) }
    val swipes = rememberSwipeGroup(listState, reloading = posts.refreshing)
    val rotatingOnScreen by remember(listState) { derivedStateOf { listState.layoutInfo.visibleItemsInfo.any { it.key == ROTATING_KEY } } }
    val words = remember(highlight) { highlight?.split(' ', '\u3000')?.filter { it.isNotEmpty() }.orEmpty() }
    if (shown.isEmpty()) {
        PageStatus(posts)
        return
    }

    LazyColumn(
        state = listState,
        modifier = Modifier.fillMaxSize().swipeGroup(swipes),
        contentPadding = PaddingValues(vertical = 6.dp),
    ) {
        if (shownRotating.isNotEmpty()) {
            item(key = ROTATING_KEY, contentType = ROTATING_KEY) {
                RotatingPinned(shownRotating, marked, active = rotatingOnScreen, onOpenPost = onOpenPost, modifier = Modifier.animateItem().then(PINNED_MARGIN))
            }
        }
        pagedItems(posts, shown, key = { it.id }, contentType = { it.pinned }) { _, post ->
            val seen = post.id in marked
            if (post.pinned) {
                PinnedStrip(post, seen, { onOpenPost(post) }, Modifier.animateItem().then(PINNED_MARGIN))
            } else {
                SwipeAction(
                    label = "屏蔽",
                    color = MaterialTheme.colorScheme.destructiveTile,
                    contentColor = MaterialTheme.colorScheme.destructive,
                    width = BLOCK_WIDTH,
                    shape = CARD_SHAPE,
                    onAction = { onBlock(post) },
                    onClick = { onOpenPost(post) },
                    group = swipes,
                    modifier = Modifier.animateItem().then(CARD_MARGIN),
                    icon = painterResource(UiR.drawable.ic_block),
                ) {
                    PostCard(post, seen, words)
                }
            }
        }
        item(key = "status", contentType = "status") { PagingStatus(posts, Modifier.fillMaxWidth().padding(20.dp)) }
    }
}

/** 帖子卡片：上面是标题（words 里的词用主题色标出来），下面一行左边是头像、作者、分区、时间，右边是计数。外框、点击和左滑由外面的 [SwipeAction] 管 */
@Composable
private fun PostCard(post: PostSummary, seen: Boolean, words: List<String>) {
    val accent = MaterialTheme.colorScheme.primary
    val title = remember(post.title, words, accent) { marked(post.title, words, accent) }
    Surface(color = MaterialTheme.colorScheme.surfaceContainerLow, modifier = Modifier.fillMaxWidth()) {
        PostCardLayout(
            title = {
                Text(
                    text = title,
                    style = MaterialTheme.typography.titleMedium,
                    color = titleColor(seen),
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            },
            author = { AuthorLine(post) },
            counts = {
                ViewCount(post.views)
                CommentCount(post.comments)
            },
        )
    }
}

/** 卡片下面一行左边的几样，排的先后就是这里的顺序 */
private enum class AuthorPart { Avatar, Name, Category, Award, ReadOnly, ReadLimit, Time }

/** 放不下时先去掉谁：只读、精品、阅读等级。普通帖子大多没有只读，精品其次，等级最常见、留到最后 */
private val DROP_ORDER = listOf(AuthorPart.ReadOnly, AuthorPart.Award, AuthorPart.ReadLimit)

/** 卡片下面一行左边：头像、作者、分区、标记、时间，放不下时按 [DROP_ORDER] 去掉标记，还放不下才把作者名截短 */
@Composable
private fun AuthorLine(post: PostSummary) {
    Layout(
        content = {
            Avatar(post.authorUid, CARD_AVATAR, Modifier.layoutId(AuthorPart.Avatar))
            Text(
                text = nameOrUid(post.authorName, post.authorUid),
                style = MaterialTheme.typography.labelMedium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.layoutId(AuthorPart.Name),
            )
            post.categoryName?.let { Tag(it, Modifier.layoutId(AuthorPart.Category)) }
            if (post.award) AwardTag(Modifier.layoutId(AuthorPart.Award))
            if (post.locked) ReadOnlyTag(Modifier.layoutId(AuthorPart.ReadOnly))
            post.readLimit?.let { ReadLimitTag(it, Modifier.layoutId(AuthorPart.ReadLimit)) }
            MetaText(relativeTime(post.lastActive), Modifier.layoutId(AuthorPart.Time))
        },
    ) { measurables, constraints ->
        val gap = AUTHOR_GAP.roundToPx()
        val parts = measurables.associateBy { it.layoutId as AuthorPart }
        val name = parts.getValue(AuthorPart.Name)
        val fixed = (parts - AuthorPart.Name).mapValues { (_, part) -> part.measure(Constraints()) }
        val nameWidth = name.maxIntrinsicWidth(constraints.maxHeight)
        val shown = fixed.keys.toMutableSet()
        fun width(nameWidth: Int) = nameWidth + shown.sumOf { fixed.getValue(it).width } + gap * shown.size
        for (part in DROP_ORDER) {
            if (width(nameWidth) <= constraints.maxWidth) break
            shown -= part
        }
        val nameRoom = (constraints.maxWidth - width(0)).coerceAtLeast(0)
        val placed = (shown.associateWith { fixed.getValue(it) } + (AuthorPart.Name to name.measure(Constraints(maxWidth = min(nameWidth, nameRoom))))).toSortedMap()
        val height = placed.values.maxOf { it.height }
        layout(constraints.maxWidth, height) {
            var x = 0
            placed.values.forEach { item ->
                item.place(x, (height - item.height) / 2)
                x += item.width + gap
            }
        }
    }
}

/** 帖子卡片的占位，和 [PostCard] 用同一个排版，换成真卡片时位置不变 */
@Composable
private fun PostCardBone() {
    val type = MaterialTheme.typography
    Surface(shape = CARD_SHAPE, color = MaterialTheme.colorScheme.surfaceContainerLow, modifier = CARD_MARGIN) {
        PostCardLayout(
            title = {
                Column {
                    TextBone(type.titleMedium, Modifier.fillMaxWidth())
                    TextBone(type.titleMedium, Modifier.fillMaxWidth(TITLE_TAIL))
                }
            },
            author = {
                AvatarBone(CARD_AVATAR)
                TextBone(type.labelMedium, Modifier.width(56.dp))
                TagBone(30.dp)
                TextBone(type.bodySmall, Modifier.width(44.dp))
            },
            counts = {
                TextBone(type.bodySmall, Modifier.width(36.dp))
                TextBone(type.bodySmall, Modifier.width(28.dp))
            },
        )
    }
}

/** 帖子卡片的排版：标题在上，下面一行左边是作者那一组，右边是计数。真卡片和占位卡片共用 */
@Composable
private fun PostCardLayout(title: @Composable () -> Unit, author: @Composable RowScope.() -> Unit, counts: @Composable RowScope.() -> Unit) {
    Column(Modifier.padding(horizontal = 14.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        title()
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp), content = author)
            counts()
        }
    }
}

/** 还没有能显示的帖子时占满页面的状态：出错时写原因；没有下一页了写"没有帖子"；其余时候画占位，接着取下一页 */
@Composable
private fun PageStatus(posts: PagedList<PostSummary, Int>) {
    val error = posts.error
    when {
        error != null -> StatusView(Icons.Outlined.Warning, error, action = StatusAction("重试", posts::loadMore).takeIf { !posts.ended })
        posts.ended && !posts.loading -> StatusView(Icons.Outlined.Info, "没有帖子")
        else -> {
            LoadMoreWhenShown(posts)
            Skeleton {
                LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(vertical = 6.dp), userScrollEnabled = false) {
                    items(BONE_CARDS) { PostCardBone() }
                }
            }
        }
    }
}

/** text 里出现 words 中任何一个词（不分大小写）的地方换成 color */
private fun marked(text: String, words: List<String>, color: Color): AnnotatedString = buildAnnotatedString {
    append(text)
    for (word in words) {
        var at = text.indexOf(word, ignoreCase = true)
        while (at >= 0) {
            addStyle(SpanStyle(color = color), at, at + word.length)
            at = text.indexOf(word, at + word.length, ignoreCase = true)
        }
    }
}

/** 帖子标题的颜色：看过的往后退一些，没看过的用平常的颜色 */
@Composable
internal fun titleColor(seen: Boolean): Color = if (seen) MaterialTheme.colorScheme.visitedTitle else Color.Unspecified

/** 离顶部超过这么多项时，先跳到这里再滑上去：从很远的地方回到顶部也很快，最后一段又是滑上去的，不生硬 */
private const val GLIDE_ITEMS = 6

/** 回到列表顶部，在首页、推荐阅读再点底部栏的这一格时用 */
private suspend fun LazyListState.scrollToTop() {
    if (firstVisibleItemIndex > GLIDE_ITEMS) scrollToItem(GLIDE_ITEMS)
    animateScrollToItem(0)
}
