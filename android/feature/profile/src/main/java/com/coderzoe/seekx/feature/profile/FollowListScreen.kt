package com.coderzoe.seekx.feature.profile

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.MemberSummary
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.Members
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.MemberList
import com.coderzoe.seekx.ui.MemberListBone
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.StatusAction
import com.coderzoe.seekx.ui.StatusView
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.Work

/** 我的关注或粉丝名单 */
enum class FollowTab(internal val title: String, internal val emptyText: String) {
    Following("关注", "还没有关注任何人"),
    Followers("粉丝", "还没有粉丝"),
}

/** 我关注的人或关注我的人。站点只给登录的账号看自己的名单，一次给出全部。下拉刷新重新取名单 */
@Composable
fun FollowListScreen(forum: Forum, tab: FollowTab, onBack: () -> Unit, onOpenProfile: (uid: Long, name: String?) -> Unit) {
    val vm: FollowListViewModel = viewModel { FollowListViewModel(forum.members, tab) }
    val listState = rememberLazyListState()
    Scaffold(
        topBar = { TopBar(title = { Text(tab.title) }, navigation = { BackButton(onBack) }, lined = listState.canScrollBackward) },
        snackbarHost = { ToastHost(vm.toasts) },
    ) { padding ->
        val members = vm.members
        val error = vm.error
        val modifier = Modifier.fillMaxSize()
        RefreshBox(refreshing = vm.refreshing, onRefresh = vm::load, modifier = Modifier.padding(padding).fillMaxSize()) {
            when {
                members.isNullOrEmpty() && vm.loading -> MemberListBone(modifier)
                error != null -> StatusView(Icons.Outlined.Warning, "名单读取失败", modifier, detail = error, action = StatusAction("重试", vm::load))
                members == null -> Unit
                members.isEmpty() -> StatusView(Icons.Outlined.Person, tab.emptyText, modifier)
                else -> MemberList(members, onOpenProfile, modifier, state = listState)
            }
        }
    }
}

/** 一份名单，打开页面时取一次。members 为 null 表示还没取到 */
internal class FollowListViewModel(private val source: Members, private val tab: FollowTab) : ViewModel() {
    var members by mutableStateOf<List<MemberSummary>?>(null)
        private set
    var error by mutableStateOf<String?>(null)
        private set
    val toasts = ToastState()

    /** 已经有名单时没取到，名单不动，只提示一句 */
    private val work = Work(viewModelScope, Throwable::userMessage) { if (members == null) error = it else toasts.show(Toast.failed(it)) }
    val loading: Boolean get() = work.running

    /** 已经有名单时重新取，就是下拉刷新 */
    val refreshing: Boolean get() = loading && members != null

    init {
        load()
    }

    fun load() = work.start {
        error = null
        members = when (tab) {
            FollowTab.Following -> source.following()
            FollowTab.Followers -> source.followers()
        }
    }
}
