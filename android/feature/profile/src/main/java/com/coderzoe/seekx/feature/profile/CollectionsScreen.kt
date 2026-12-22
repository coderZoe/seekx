package com.coderzoe.seekx.feature.profile

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.MemberPost
import com.coderzoe.seekx.data.Collections
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.PagedList
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.rememberToastState

/** 我收藏的帖子，是站点上的收藏，和网页同步。站点只给标题和阅读等级，每条就显示这两样。下拉刷新从第 1 页重新取 */
@Composable
fun CollectionsScreen(forum: Forum, onBack: () -> Unit, onOpenPost: (PostTarget) -> Unit) {
    val vm: CollectionsViewModel = viewModel { CollectionsViewModel(forum.collections) }
    val marked by forum.history.marked.collectAsStateWithLifecycle()
    val listState = rememberLazyListState()
    val toasts = rememberToastState()
    Scaffold(
        topBar = { TopBar(title = { Text("收藏") }, navigation = { BackButton(onBack) }, lined = listState.canScrollBackward) },
        snackbarHost = { ToastHost(toasts) },
    ) { padding ->
        RefreshBox(refreshing = vm.posts.refreshing, onRefresh = { vm.posts.refresh(toasts) }, modifier = Modifier.padding(padding).fillMaxSize()) {
            PostList(vm.posts, "还没有收藏", marked, state = listState) { onOpenPost(PostTarget(it.postId, it.title)) }
        }
    }
}

internal class CollectionsViewModel(collections: Collections) : ViewModel() {
    val posts = PagedList(viewModelScope, Throwable::userMessage, MemberPost::postId, collections::posts)
}
