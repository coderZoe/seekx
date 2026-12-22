package com.coderzoe.seekx.feature.post

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.PostPage
import com.coderzoe.seekx.core.ReadLimit
import com.coderzoe.seekx.core.ReplyEntry
import com.coderzoe.seekx.core.SiteUser
import com.coderzoe.seekx.data.Posts
import com.coderzoe.seekx.data.SiteWork
import com.coderzoe.seekx.data.isGone
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Toast
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** 一次让列表移过去：floor 是要去的那一层，为 null 时回到最上面；sequence 让连着移到同一处也能触发 */
internal data class Jump(val floor: Int?, val sequence: Int)

/** 列表里的一层楼。热评和它在主列表里的那层是两份，hot 用来区分 */
internal data class FloorId(val floor: Int, val hot: Boolean)

/** 加载失败的原因。gone 表示帖子已经不存在或者没有查看权限，重试也没用 */
internal data class LoadError(val message: String, val gone: Boolean)

/** 已加载的内容，列表的行由它生成：loaded 是取到过页没有，title 在那之前是打开时已经知道的标题，从链接点进来时为 null */
internal data class PostContent(
    val title: String?,
    val loaded: Boolean = false,
    val op: SiteUser? = null,
    val category: String? = null,
    val categoryName: String? = null,
    val views: Int? = null,
    val pageCount: Int = 1,
    val firstPage: Int = 1,
    val lastPage: Int = 0,
    val floorCount: Int? = null,
    val collected: Boolean = false,
    val collectionCount: Int = 0,
    val award: Boolean = false,
    val locked: Boolean = false,
    val readLimit: ReadLimit? = null,
    val comments: List<Comment> = emptyList(),
    val hot: List<Comment> = emptyList(),
    val replies: Map<Int, List<ReplyEntry>> = emptyMap(),
    val expanded: Set<FloorId> = emptySet(),
    /** 点开了的折着的楼层（屏蔽的人的），按楼层号；离开帖子就忘了 */
    val unfolded: Set<Int> = emptySet(),
) {
    val hasMoreAfter: Boolean get() = lastPage < pageCount
}

/** 帖子的楼层数据：列表始终是连续的若干页，向上向下按需取，跳得太远时换成目标所在的页 */
internal class PostFeed(
    private val posts: Posts,
    private val postId: Long,
    title: String?,
    private val listedCount: Int?,
    private val scope: CoroutineScope,
    private val notify: (Toast) -> Unit,
) {
    private enum class Placement { Replace, Append, Prepend }

    private val pages = mutableMapOf<Int, PostPage>()
    private var loadJob: Job? = null
    private var jumpSequence = 0

    /** 后台接着补的页，用户还没在等 */
    private val ahead = SiteWork.prefetch("帖子后面的页")

    var content by mutableStateOf(PostContent(title))
        private set
    var loading by mutableStateOf(false)
        private set
    /** 用户下拉刷新、第一页还没取回来；后台接着补的页不算 */
    var refreshing by mutableStateOf(false)
        private set
    var error by mutableStateOf<LoadError?>(null)
        private set
    var jump by mutableStateOf<Jump?>(null)
        private set

    /** 正在取目标所在的页时的目标楼层 */
    var pendingFloor by mutableStateOf<Int?>(null)
        private set

    /** 用户名对应的 uid，由看过的楼层累积，回复标签和引用卡片的头像用它 */
    val uids = mutableStateMapOf<String, Long>()

    /** 打开帖子，floor 是要跳到的楼层 */
    fun open(floor: Int?) {
        if (floor == null) {
            load(1..1, Placement.Replace)
        } else {
            val page = NodeSeek.pageOfFloor(floor)
            loadForJump(page..page, Placement.Replace, floor)
        }
    }

    /** 现在能往后取一页：取到过、后面还有页、没在取、没出错、没在跳 */
    val canLoadNext: Boolean get() = content.loaded && content.hasMoreAfter && idle

    /** 现在能往前取一页 */
    val canLoadPrevious: Boolean get() = content.loaded && content.firstPage > 1 && idle

    private val idle: Boolean get() = !loading && error == null && jump == null

    fun loadNext() {
        if (!canLoadNext) return
        val next = content.lastPage + 1
        load(next..next, Placement.Append)
    }

    fun loadPrevious() {
        if (!canLoadPrevious) return
        val previous = content.firstPage - 1
        load(previous..previous, Placement.Prepend)
    }

    fun retry() {
        error = null
        if (content.comments.isEmpty()) load(1..1, Placement.Replace) else loadNext()
    }

    /** 回到第 1 页的最上面：已经从第 1 页连着取到这里时不用再取，否则换成第 1 页，取过的页不再请求 */
    fun showStart() {
        if (content.firstPage > 1) load(1..1, Placement.Replace)
        jump = Jump(null, ++jumpSequence)
    }

    /** 从头重新取 */
    fun refresh() {
        pages.clear()
        refreshing = true
        load(1..1, Placement.Replace)
    }

    /** 重新取最后一页，看有没有新回复 */
    fun reloadEnd() {
        val last = content.lastPage
        pages.remove(last)
        load(last..last, Placement.Append)
    }

    fun toggleReplies(id: FloorId) {
        val expanded = if (id in content.expanded) content.expanded - id else content.expanded + id
        content = content.copy(expanded = expanded)
    }

    /** 点开或收起一层折着的楼层 */
    fun toggleFolded(floor: Int) {
        val unfolded = if (floor in content.unfolded) content.unfolded - floor else content.unfolded + floor
        content = content.copy(unfolded = unfolded)
    }

    /** 跳到某层 */
    fun jumpTo(floor: Int) {
        val first = content.firstPage
        val last = content.lastPage
        val page = minOf(NodeSeek.pageOfFloor(floor), content.pageCount)
        when {
            page in first..last -> requestJump(floor)
            page > last && page - last <= CONNECT_PAGES -> loadForJump(last + 1..page, Placement.Append, floor)
            page < first && first - page <= CONNECT_PAGES -> loadForJump(first - 1 downTo page, Placement.Prepend, floor)
            else -> loadForJump(page..page, Placement.Replace, floor)
        }
    }

    /** handled 这一次移完了，或者移的途中被手指打断；这期间又要移到别处时不算 */
    fun onJumpHandled(handled: Jump) {
        if (jump == handled) jump = null
    }

    /** 重新取楼层所在的页并跳过去，用于发布和编辑之后。那一页和列表相连时并入，否则换成那一页 */
    fun reloadFloor(floor: Int) {
        val page = NodeSeek.pageOfFloor(floor)
        pages.remove(page)
        val connected = page in content.firstPage..content.lastPage + 1
        loadForJump(page..page, if (connected) Placement.Append else Placement.Replace, floor)
    }

    /** 主楼：第一页已经取到时直接用，从后面的页打开时先取第一页 */
    suspend fun mainFloor(): Comment = checkNotNull(fetch(1).comments.firstOrNull { it.floor == 0 }) { "第一页里没有主楼" }

    fun updateComment(id: Long, change: (Comment) -> Comment) {
        fun List<Comment>.updated() = map { if (it.id == id) change(it) else it }
        pages.replaceAll { _, page -> page.copy(comments = page.comments.updated()) }
        content = content.copy(comments = content.comments.updated(), hot = content.hot.updated())
    }

    fun setCollected(collected: Boolean, count: Int) {
        pages.replaceAll { _, page -> page.copy(collected = collected, collectionCount = count) }
        content = content.copy(collected = collected, collectionCount = count)
    }

    private fun loadForJump(pages: IntProgression, placement: Placement, floor: Int) {
        pendingFloor = floor
        load(pages, placement, floor)
    }

    private fun requestJump(floor: Int) {
        pendingFloor = null
        if (content.comments.any { it.floor == floor }) {
            jump = Jump(floor, ++jumpSequence)
        } else {
            notify(Toast.failed("#$floor 不存在"))
        }
    }

    /** 取用户要看的 numbers 这几页；不超过 [EAGER_PAGE_LIMIT] 页的帖子，接着在后台把后面的页取完 */
    private fun load(numbers: IntProgression, placement: Placement, jumpFloor: Int? = null) {
        loadJob?.cancel()
        loading = true
        error = null
        loadJob = scope.launch {
            try {
                numbers.forEach { merge(fetch(it), placement) }
                refreshing = false
                jumpFloor?.let(::requestJump)
                withContext(ahead) {
                    while (content.pageCount <= EAGER_PAGE_LIMIT && content.hasMoreAfter) {
                        merge(fetch(content.lastPage + 1), Placement.Append)
                    }
                }
                loading = false
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                loading = false
                refreshing = false
                pendingFloor = null
                if (jumpFloor == null) error = LoadError(e.userMessage(), e.isGone) else notify(Toast.failed(e.userMessage()))
            }
        }
    }

    private suspend fun fetch(number: Int): PostPage =
        pages[number] ?: posts.page(postId, number).also { pages[number] = it }

    /** 并入一页。热评和置顶回复除了在第 1 页出现，也在各自的页里，主列表只收属于这一页的楼层 */
    private fun merge(page: PostPage, placement: Placement) {
        val floors = page.comments.filter { NodeSeek.pageOfFloor(it.floor) == page.page }.sortedBy { it.floor }
        val comments = when (placement) {
            Placement.Replace -> floors
            Placement.Append -> (content.comments.filterNot { NodeSeek.pageOfFloor(it.floor) == page.page } + floors).sortedBy { it.floor }
            Placement.Prepend -> floors + content.comments
        }
        page.comments.forEach { comment ->
            val (uid, name) = comment.author.user
            if (uid != null && name != null) uids[name] = uid
        }
        val seen = pages.values.flatMap { it.comments }
        val lastPage = when (placement) {
            Placement.Replace -> page.page
            Placement.Append -> maxOf(content.lastPage, page.page)
            Placement.Prepend -> content.lastPage
        }
        content = content.copy(
            title = page.title,
            loaded = true,
            op = page.op ?: content.op,
            category = page.category,
            categoryName = page.categoryName,
            views = page.views,
            pageCount = page.pageCount,
            firstPage = if (placement == Placement.Append) content.firstPage else page.page,
            lastPage = lastPage,
            floorCount = floorCount(seen.maxOf { it.floor }, lastPage == page.pageCount),
            collected = page.collected,
            collectionCount = page.collectionCount,
            award = page.award,
            locked = page.locked,
            readLimit = page.readLimit,
            comments = comments,
            hot = if (page.page == 1) page.comments.filter { it.hot || it.pinned } else content.hot,
            replies = NodeSeek.replies(seen),
        )
    }

    /** 总楼层数：页面里没有这个数，来自帖子列表，或者取到最后一页时看到的最高楼层 */
    private fun floorCount(highest: Int, reachedEnd: Boolean): Int? = when {
        listedCount != null -> maxOf(listedCount, highest)
        reachedEnd -> highest
        else -> null
    }
}
