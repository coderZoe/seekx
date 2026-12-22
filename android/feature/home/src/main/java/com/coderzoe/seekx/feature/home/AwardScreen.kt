package com.coderzoe.seekx.feature.home

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Scaffold
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.PostSummary
import com.coderzoe.seekx.core.Sort
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.PagedList
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.launch

/** 推荐阅读：站点的精品帖，和首页一样的帖子列表，能换排序、左滑屏蔽；放在底部栏首页右边那一格，bottomBar 是底部栏，refreshes 发出时回到顶部并刷新 */
@Composable
fun AwardScreen(
    forum: Forum,
    onOpenPost: (PostTarget) -> Unit,
    toasts: ToastState,
    bottomBar: @Composable () -> Unit,
    refreshes: Flow<Unit>,
) {
    val vm: AwardViewModel = viewModel { AwardViewModel(forum) }
    val filter by forum.postFilter.collectAsStateWithLifecycle()
    val marked by forum.history.marked.collectAsStateWithLifecycle()
    val listState = rememberPostListState(vm.sort)
    val refresh = { vm.posts.refresh(toasts) }
    RefreshOnReselect(listState, refreshes, refresh)

    Scaffold(
        topBar = {
            TopBar(
                title = { SortedTitle("推荐阅读", vm.sort, afterButton = false, vm::selectSort) },
                centered = false,
                lined = listState.canScrollBackward,
            )
        },
        bottomBar = bottomBar,
        snackbarHost = { ToastHost(toasts) },
    ) { padding ->
        RefreshBox(
            refreshing = vm.posts.refreshing,
            onRefresh = refresh,
            modifier = Modifier.padding(padding).fillMaxSize(),
        ) {
            PostList(
                posts = vm.posts,
                rotating = emptyList(),
                filter = filter,
                listState = listState,
                marked = marked,
                onOpenPost = { post -> onOpenPost(post.target()) },
                onBlock = { post -> blockPost(forum.blockedPosts, post, toasts) },
            )
        }
    }
}

/** 推荐阅读：排序和帖子，登录或退出后重新取 */
internal class AwardViewModel(private val forum: Forum) : ViewModel() {
    var sort by mutableStateOf(Sort.ReplyTime)
        private set

    val posts = PagedList<PostSummary, Int>(viewModelScope, Throwable::userMessage, PostSummary::id) { page -> forum.posts.award(sort, page) }

    init {
        viewModelScope.launch { forum.login.changes.collect { posts.reload() } }
    }

    /** 换一种排序，从第一页重新取 */
    fun selectSort(next: Sort) {
        if (next == sort) return
        sort = next
        posts.restart()
    }
}
