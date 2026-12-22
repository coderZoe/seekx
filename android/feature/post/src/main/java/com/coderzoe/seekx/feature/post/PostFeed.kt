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

/** 帖子的楼层数据：列表始终是连续的若干页，向上向下按需取，跳得太远时换成目标所在的页；listed 说一层楼在不在列表里（屏蔽的人的可能不在），不在的跳不过去 */
internal class PostFeed(
    private val posts: Posts,
    private val postId: Long,
    title: String?,
    private val listedCount: Int?,
    private val scope: CoroutineScope,
    private val listed: (Comment) -> Boolean,
    private val notify: (Toast) -> Unit,
) {
    private enum class Placement { Replace, Append, Prepend }

    /** 一次加载：取 pages 这几页，按 placement 并进列表，floor 不为 null 时取完跳到那一层；fresh 为 true 时取过的页也向站点重新取 */
    private class Load(val pages: IntProgression, val placement: Placement, val floor: Int? = null, val fresh: Boolean = false)

    /** 没取到的一次加载和原因，重试就是重做这一次 */
    private class Failure(val load: Load, val reason: LoadError)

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
    private var failure by mutableStateOf<Failure?>(null)
    private var previousFailure by mutableStateOf<Failure?>(null)

    /** 没取到的原因：还没有内容时占满页面，有内容时写在列表末尾。出了错就停下，等用户点重试 */
    val error: LoadError? get() = failure?.reason

    /** 往前取一页没取到的原因，写在列表最上面 */
    val previousError: LoadError? get() = previousFailure?.reason

    var jump by mutableStateOf<Jump?>(null)
        private set

    /** 正在取目标所在的页时的目标楼层 */
    var pendingFloor by mutableStateOf<Int?>(null)
        private set

    /** 用户名对应的 uid，由看过的楼层累积，回复标签和引用卡片的头像用它 */
    val uids = mutableStateMapOf<String, Long>()

    /** 打开帖子，floor 是要跳到的楼层 */
    fun open(floor: Int?) {
        val page = floor?.let(NodeSeek::pageOfFloor) ?: 1
        start(Load(page..page, Placement.Replace, floor))
    }

    /** 现在能往后取一页：取到过、后面还有页、没在取、上次没出错、没在跳 */
    val canLoadNext: Boolean get() = content.loaded && content.hasMoreAfter && idle && failure == null

    /** 现在能往前取一页 */
    val canLoadPrevious: Boolean get() = content.loaded && content.firstPage > 1 && idle && previousFailure == null

    private val idle: Boolean get() = !loading && jump == null

    fun loadNext() {
        if (canLoadNext) start(Load(content.lastPage + 1..content.lastPage + 1, Placement.Append))
    }

    fun loadPrevious() {
        if (canLoadPrevious) start(Load(content.firstPage - 1..content.firstPage - 1, Placement.Prepend))
    }

    /** 重做 [error] 说的那一次 */
    fun retry() {
        failure?.let { start(it.load) }
    }

    /** 重做 [previousError] 说的那一次 */
    fun retryPrevious() {
        previousFailure?.let { start(it.load) }
    }

    /** 回到第 1 页的最上面：已经从第 1 页连着取到这里时不用再取，否则换成第 1 页，取过的页不再请求 */
    fun showStart() {
        if (content.firstPage > 1) start(Load(1..1, Placement.Replace))
        jump = Jump(null, ++jumpSequence)
    }

    /** 从头重新取 */
    fun refresh() {
        start(Load(1..1, Placement.Replace, fresh = true), pulled = true)
    }

    /** 重新取最后一页，看有没有新回复 */
    fun reloadEnd() {
        start(Load(content.lastPage..content.lastPage, Placement.Append, fresh = true))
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
            page > last && page - last <= CONNECT_PAGES -> start(Load(last + 1..page, Placement.Append, floor))
            page < first && first - page <= CONNECT_PAGES -> start(Load(first - 1 downTo page, Placement.Prepend, floor))
            else -> start(Load(page..page, Placement.Replace, floor))
        }
    }

    /** handled 这一次移完了，或者移的途中被手指打断；这期间又要移到别处时不算 */
    fun onJumpHandled(handled: Jump) {
        if (jump == handled) jump = null
    }

    /** 重新取楼层所在的页并跳过去，用于发布和编辑之后。那一页和列表相连时并入，否则换成那一页 */
    fun reloadFloor(floor: Int) {
        val page = NodeSeek.pageOfFloor(floor)
        val connected = page in content.firstPage..content.lastPage + 1
        start(Load(page..page, if (connected) Placement.Append else Placement.Replace, floor, fresh = true))
    }

    /** 主楼：第一页已经取到时直接用，从后面的页打开时先取第一页 */
    suspend fun mainFloor(): Comment = checkNotNull(fetch(1, fresh = false).comments.firstOrNull { it.floor == 0 }) { "第一页里没有主楼" }

    fun updateComment(id: Long, change: (Comment) -> Comment) {
        fun List<Comment>.updated() = map { if (it.id == id) change(it) else it }
        pages.replaceAll { _, page -> page.copy(comments = page.comments.updated()) }
        content = content.copy(comments = content.comments.updated(), hot = content.hot.updated())
    }

    fun setCollected(collected: Boolean, count: Int) {
        content = content.copy(collected = collected, collectionCount = count)
    }

    private fun requestJump(floor: Int) {
        pendingFloor = null
        val target = content.comments.firstOrNull { it.floor == floor }
        when {
            target == null -> notify(Toast.failed("#$floor 不存在"))
            !listed(target) -> notify(Toast.hint("这一层已被屏蔽"))
            else -> jump = Jump(floor, ++jumpSequence)
        }
    }

    /** 停下还没做完的那次，做 load，pulled 为 true 时是用户下拉刷新；不超过 [EAGER_PAGE_LIMIT] 页的帖子，接着在后台把后面的页取完 */
    private fun start(load: Load, pulled: Boolean = false) {
        loadJob?.cancel()
        loading = true
        refreshing = pulled
        pendingFloor = load.floor
        if (load.placement != Placement.Prepend) failure = null
        if (load.placement != Placement.Append) previousFailure = null
        loadJob = scope.launch {
            if (perform(load)) {
                withContext(ahead) {
                    while (content.pageCount <= EAGER_PAGE_LIMIT && content.hasMoreAfter) {
                        val next = content.lastPage + 1
                        if (!perform(Load(next..next, Placement.Append))) break
                    }
                }
            }
            loading = false
        }
    }

    /** 做一次加载，都取到了返回 true */
    private suspend fun perform(load: Load): Boolean {
        try {
            load.pages.forEach { number ->
                val page = fetch(number, load.fresh)
                if (load.fresh && load.placement == Placement.Replace) pages.keys.retainAll(setOf(number))
                merge(page, load)
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            fail(load, LoadError(e.userMessage(), e.isGone))
            return false
        }
        refreshing = false
        load.floor?.let(::requestJump)
        return true
    }

    /** 已经有内容时，跳楼层和下拉刷新没取到只提示一句，列表还是原来的样子；别的记下来，显示在取的那一头 */
    private fun fail(load: Load, reason: LoadError) {
        when {
            content.loaded && (load.floor != null || refreshing) -> notify(Toast.failed(reason.message))
            load.placement == Placement.Prepend -> previousFailure = Failure(load, reason)
            else -> failure = Failure(load, reason)
        }
        refreshing = false
        pendingFloor = null
    }

    /** 第 number 页，取过的直接用；fresh 为 true 时向站点重新取，取到了再换掉旧的 */
    private suspend fun fetch(number: Int, fresh: Boolean): PostPage =
        pages[number].takeUnless { fresh } ?: posts.page(postId, number).also { pages[number] = it }

    /**
     * 把 load 取到的一页并进来。热评和置顶回复除了在第 1 页出现，也在各自的页里，主列表只收属于这一页的楼层。
     * 收藏没收藏每一页都带着，只在第一次取到和重新取时照页面的：接着往后、往前取的页可能是点收藏之前发出去的
     */
    private fun merge(page: PostPage, load: Load) {
        val placement = load.placement
        val renewed = !content.loaded || load.fresh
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
            floorCount = floorCount(seen.maxOfOrNull { it.floor } ?: 0, lastPage == page.pageCount),
            collected = if (renewed) page.collected else content.collected,
            collectionCount = if (renewed) page.collectionCount else content.collectionCount,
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
