package com.coderzoe.seekx.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.lazy.LazyItemScope
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import com.coderzoe.seekx.core.Page
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/** 一页页往下取的列表：fetch 的参数是上一页给的 next，第一页为 null；idOf 认出两页里重复的条目，只留先到的。同一时间只取一页 */
@Stable
class PagedList<T, K : Any>(
    private val scope: CoroutineScope,
    private val errorText: (Exception) -> String,
    private val idOf: (T) -> Any,
    private val fetch: suspend (after: K?) -> Page<T, K>,
) {
    var items by mutableStateOf<List<T>>(emptyList())
        private set
    var loading by mutableStateOf(false)
        private set
    var ended by mutableStateOf(false)
        private set
    var error by mutableStateOf<String?>(null)
        private set

    /** 正在下拉刷新 */
    var refreshing by mutableStateOf(false)
        private set

    /** 已经开始取过 */
    var started by mutableStateOf(false)
        private set

    /** 第一页还没到：没开始取，或者正在取、也没出错 */
    val waitingFirst: Boolean get() = items.isEmpty() && error == null && (loading || !started)

    /** 能自己接着往下取：没在取、还有下一页、上次没出错，出错后等用户点重试 */
    val canLoadMore: Boolean get() = !loading && !ended && error == null

    private var next: K? = null
    private var job: Job? = null
    private var round = 0

    /** 取下一页，还没取过时取第一页，出错后的重试也是它 */
    fun loadMore() {
        if (loading || ended) return
        load(next) { page -> merged(items, page) }
    }

    /** 下拉刷新：重新取第一页，还没取过的列表不用刷新。已经有内容时没取到，内容不动，在 toasts 里提示一句 */
    fun refresh(toasts: ToastState) {
        if (!started) return
        job?.cancel()
        refreshing = true
        load(null, toasts) { page -> merged(emptyList(), page) }
    }

    /** 重新取第一页，取到后换掉现有内容，取的时候现有内容留着 */
    fun reload() {
        job?.cancel()
        load(null) { page -> merged(emptyList(), page) }
    }

    /** 清掉现有内容，回到还没取过的样子 */
    fun restart() {
        job?.cancel()
        round++
        items = emptyList()
        next = null
        loading = false
        ended = false
        error = null
        refreshing = false
        started = false
    }

    private fun merged(shown: List<T>, page: List<T>): List<T> {
        val seen = shown.mapTo(HashSet(), idOf)
        return shown + page.filter { seen.add(idOf(it)) }
    }

    /** 取 after 后面的那一页，用 merge 并进来；没取到时原因记在 [error] 里，已经有内容又给了 toasts 时只在那里提示 */
    private fun load(after: K?, toasts: ToastState? = null, merge: (List<T>) -> List<T>) {
        val current = ++round
        loading = true
        started = true
        error = null
        job = scope.launch {
            try {
                val page = fetch(after)
                items = merge(page.items)
                next = page.next
                ended = page.next == null
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                if (toasts != null && items.isNotEmpty()) toasts.show(Toast.failed(errorText(e))) else error = errorText(e)
            } finally {
                if (current == round) {
                    loading = false
                    refreshing = false
                }
            }
        }
    }
}

/** 列表末尾的那一行（占位、加载圈）：它在屏幕上、list 能接着取时取下一页，取完它还在屏幕上就接着取 */
@Composable
fun LoadMoreWhenShown(list: PagedList<*, *>) {
    val can = list.canLoadMore
    LaunchedEffect(list, can) { if (can) list.loadMore() }
}

/** 显示列表第 index 项（一共 count 项）的那一行：离末尾不到 [PAGED_LIST_PRELOAD] 项时，在屏幕上就取下一页 */
@Composable
fun LoadMoreNearEnd(list: PagedList<*, *>, index: Int, count: Int) {
    if (index >= count - PAGED_LIST_PRELOAD) LoadMoreWhenShown(list)
}

/** items 一项一行（可以是 list 的条目过滤后的），离末尾不到 [PAGED_LIST_PRELOAD] 项的行在屏幕上时 list 取下一页 */
fun <T> LazyListScope.pagedItems(
    list: PagedList<*, *>,
    items: List<T>,
    key: ((T) -> Any)? = null,
    contentType: (T) -> Any? = { null },
    itemContent: @Composable LazyItemScope.(index: Int, item: T) -> Unit,
) {
    itemsIndexed(items, key = key?.let { k -> { _, item -> k(item) } }, contentType = { _, item -> contentType(item) }) { index, item ->
        LoadMoreNearEnd(list, index, items.size)
        itemContent(index, item)
    }
}

/** list 的最后一行，居中：正在取时是加载圈，出错时写原因（还有下一页时能重试），取完了显示 endedContent；它在屏幕上时取下一页 */
@Composable
fun PagingStatus(list: PagedList<*, *>, modifier: Modifier = Modifier, endedContent: @Composable () -> Unit = { ListEnd("没有更多了") }) {
    LoadMoreWhenShown(list)
    val error = list.error
    Box(modifier, contentAlignment = Alignment.Center) {
        when {
            error != null -> ListNote(error, action = "重试".takeIf { !list.ended }, onAction = list::loadMore)
            list.loading && !list.refreshing -> ListLoading()
            list.ended -> endedContent()
        }
    }
}
