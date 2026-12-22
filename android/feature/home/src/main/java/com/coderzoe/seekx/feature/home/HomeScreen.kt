package com.coderzoe.seekx.feature.home

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalNavigationDrawer
import androidx.compose.material3.Scaffold
import androidx.compose.material3.rememberDrawerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.SessionState
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.panelScrim
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.launch

/**
 * 首页：分区抽屉、帖子列表和搜索；搜索打开时整页盖上 [HomeSearch]，登录、退出或换账号时收起。
 * refreshes 发出时回到顶部并刷新，bottomBar 的参数是正在看的分区的代号，看"全部"时为 null
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(
    forum: Forum,
    onOpenPost: (PostTarget) -> Unit,
    onOpenProfile: (uid: Long, name: String?) -> Unit,
    toasts: ToastState,
    bottomBar: @Composable (category: String?) -> Unit,
    refreshes: Flow<Unit>,
) {
    val vm: HomeViewModel = viewModel { HomeViewModel(forum) }
    val search: SearchViewModel = viewModel { SearchViewModel(forum) }
    val view = vm.view
    val filter by forum.postFilter.collectAsStateWithLifecycle()
    val session by forum.login.session.collectAsStateWithLifecycle()
    val marked by forum.history.marked.collectAsStateWithLifecycle()
    val categories by forum.categories.all.collectAsStateWithLifecycle()
    val searchable by forum.categories.searchable.collectAsStateWithLifecycle(emptyList())
    val history by forum.searchHistory.entries.collectAsStateWithLifecycle()
    val listState = rememberPostListState(view.category?.key, view.sort)
    val drawerState = rememberDrawerState(DrawerValue.Closed)
    val scope = rememberCoroutineScope()
    var searching by rememberSaveable { mutableStateOf(false) }
    val canSearch = session is SessionState.LoggedIn

    val refresh = { vm.posts.refresh(toasts) }
    RefreshOnReselect(listState, refreshes, refresh)
    BackHandler(enabled = drawerState.isOpen) { scope.launch { drawerState.close() } }
    LaunchedEffect(canSearch) { if (!canSearch) searching = false }
    LaunchedEffect(Unit) { forum.login.changes.collect { searching = false } }

    Box(Modifier.fillMaxSize()) {
        ModalNavigationDrawer(
            drawerState = drawerState,
            gesturesEnabled = drawerState.isOpen,
            scrimColor = MaterialTheme.colorScheme.panelScrim,
            drawerContent = {
                CategoryDrawer(categories, view.category) { category ->
                    vm.selectCategory(category)
                    scope.launch { drawerState.close() }
                }
            },
        ) {
            Scaffold(
                topBar = {
                    HomeTopBar(
                        title = view.category?.name ?: "全部",
                        sort = view.sort,
                        canSearch = canSearch,
                        lined = listState.canScrollBackward,
                        onOpenDrawer = { scope.launch { drawerState.open() } },
                        onSelectSort = vm::selectSort,
                        onOpenSearch = { searching = true },
                    )
                },
                bottomBar = { bottomBar(view.category?.key) },
                snackbarHost = { if (!searching) ToastHost(toasts) },
            ) { padding ->
                RefreshBox(
                    refreshing = vm.posts.refreshing,
                    onRefresh = refresh,
                    modifier = Modifier.padding(padding).fillMaxSize(),
                ) {
                    PostList(
                        posts = vm.posts,
                        rotating = vm.rotating,
                        filter = filter,
                        listState = listState,
                        marked = marked,
                        onOpenPost = { post -> onOpenPost(post.target()) },
                        onBlock = { post -> blockPost(forum.blockedPosts, post, toasts) },
                    )
                }
            }
        }
        HomeSearch(
            vm = search,
            visible = searching,
            categories = categories,
            searchable = searchable,
            history = history,
            filter = filter,
            marked = marked,
            toasts = toasts,
            onOpenPost = { post -> onOpenPost(post.target()) },
            onBlock = { post -> blockPost(forum.blockedPosts, post, toasts) },
            onOpenProfile = onOpenProfile,
            onClose = { searching = false },
        )
    }
}
