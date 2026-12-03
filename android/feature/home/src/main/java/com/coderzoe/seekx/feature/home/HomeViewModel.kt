package com.coderzoe.seekx.feature.home

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.coderzoe.seekx.core.Category
import com.coderzoe.seekx.core.PostSummary
import com.coderzoe.seekx.core.Sort
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.PagedList
import kotlinx.coroutines.launch

/** 首页在看什么：分区（null 是全部）和排序 */
internal data class HomeView(val category: Category? = null, val sort: Sort = Sort.ReplyTime)

/** 首页：在看什么、它的帖子，和第一页最上面轮流显示的置顶帖 */
internal class HomeViewModel(private val forum: Forum) : ViewModel() {
    var view by mutableStateOf(HomeView())
        private set

    var rotating by mutableStateOf(emptyList<PostSummary>())
        private set

    val posts = PagedList<PostSummary, Int>(viewModelScope, Throwable::userMessage, PostSummary::id) { page ->
        val current = view
        val result = forum.posts.list(current.category?.key, current.sort, page)
        if (page == null) rotating = result.rotating
        result
    }

    init {
        viewModelScope.launch {
            // 登录或退出后重新取
            forum.login.changes.collect { refresh() }
        }
        viewModelScope.launch {
            // 首页显示的版块改了，正在看"全部"时重新取
            forum.homeSections.changes.collect { if (view.category == null) refresh() }
        }
    }

    fun refresh() = posts.refresh()

    fun selectCategory(category: Category?) {
        if (category?.key != view.category?.key) show(view.copy(category = category))
    }

    fun selectSort(sort: Sort) {
        if (sort != view.sort) show(view.copy(sort = sort))
    }

    /** 换成看 next，从第一页重新取 */
    private fun show(next: HomeView) {
        view = next
        rotating = emptyList()
        posts.restart()
    }
}
