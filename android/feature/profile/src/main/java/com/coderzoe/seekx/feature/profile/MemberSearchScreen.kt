package com.coderzoe.seekx.feature.profile

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.Scaffold
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.MemberSummary
import com.coderzoe.seekx.data.Blocks
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.Members
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.MemberResults
import com.coderzoe.seekx.ui.SearchField
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.CoroutineScope

/** 按用户名找人：名字里包含输入内容的都列出来，按键盘上的搜索才查，点一个人进他的主页 */
@Composable
fun MemberSearchScreen(forum: Forum, onBack: () -> Unit, onOpenProfile: (uid: Long, name: String?) -> Unit) {
    MemberSearchPage(forum.members, "搜索用户名", onBack, onOpenProfile)
}

/** 搜要屏蔽的人：和找人一样按名字搜，每人卡片右边一个"屏蔽"，点卡片本身进主页；已经在名单里的是灰的"已屏蔽"，正在屏蔽时那个按钮转圈、别的不能点，名单还没取到时都不能点 */
@Composable
fun BlockSearchScreen(forum: Forum, onBack: () -> Unit, onOpenProfile: (uid: Long, name: String?) -> Unit) {
    val vm: BlockSearchViewModel = viewModel { BlockSearchViewModel(forum.blocks, forum.actionScope) }
    val buttons = vm.buttons
    MemberSearchPage(forum.members, "搜索要屏蔽的用户", onBack, onOpenProfile, toastHost = { ToastHost(vm.toasts) }) { member ->
        val blocked = buttons.stateOf(member.uid)
        val busy = buttons.changing(member.uid)
        CapsuleButton(
            if (blocked == Blocked.Yes) "已屏蔽" else "屏蔽",
            { member.name?.let { buttons.block(member.uid, it) } },
            size = ButtonSize.Small,
            enabled = blocked == Blocked.No && buttons.canChange(member.uid, member.name) && (!buttons.busy || busy),
            busy = busy,
        )
    }
}

/** 搜人页：上面是搜索框，下面是结果。trailing 不为 null 时每人卡片右边放它给的东西 */
@Composable
private fun MemberSearchPage(
    members: Members,
    hint: String,
    onBack: () -> Unit,
    onOpenProfile: (uid: Long, name: String?) -> Unit,
    toastHost: @Composable () -> Unit = {},
    trailing: (@Composable (MemberSummary) -> Unit)? = null,
) {
    val vm: MemberSearchViewModel = viewModel { MemberSearchViewModel(members) }
    val listState = rememberLazyListState()
    Scaffold(
        topBar = {
            TopBar(
                title = { SearchField(hint, vm::search) },
                navigation = { BackButton(onBack) },
                centered = false,
                lined = listState.canScrollBackward,
            )
        },
        snackbarHost = toastHost,
    ) { padding ->
        MemberResults(vm.members, vm.loading, vm.error, vm::retry, onOpenProfile, Modifier.padding(padding).fillMaxSize().imePadding(), listState, trailing)
    }
}

/** 找人的结果。members 为 null 表示还没搜过；搜新名字时替换掉还没回来的那次 */
internal class MemberSearchViewModel(private val source: Members) : ViewModel() {
    var members by mutableStateOf<List<MemberSummary>?>(null)
        private set
    var error by mutableStateOf<String?>(null)
        private set
    private val work = Work(viewModelScope, Throwable::userMessage) { error = it }
    val loading: Boolean get() = work.running

    private var name = ""

    fun search(name: String) {
        this.name = name
        retry()
    }

    fun retry() = work.restart {
        error = null
        members = source.find(name)
    }
}

/** 搜人屏蔽的页面状态：正在屏蔽谁、出错时提示一次 */
internal class BlockSearchViewModel(blocks: Blocks, actionScope: CoroutineScope) : ViewModel() {
    val toasts = ToastState()

    val buttons = BlockButtons(blocks, viewModelScope, actionScope) { toasts.show(Toast.failed(it)) }
}
