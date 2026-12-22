package com.coderzoe.seekx.feature.messages

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.coderzoe.seekx.data.Chats
import com.coderzoe.seekx.data.Notices
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.Work

/** 消息页。对话和通知由 [Chats]、[Notices] 保持最新，这里只在还没取过时取一次，以及用户下拉时重新取 */
internal class MessagesViewModel(private val notices: Notices, private val chats: Chats) : ViewModel() {
    var error by mutableStateOf<String?>(null)
        private set
    private val loading = Work(viewModelScope, Throwable::userMessage, ::onFailed)

    /** 用户下拉刷新时提示写在哪，不是下拉刷新时为 null */
    private var pulled by mutableStateOf<ToastState?>(null)

    /** 用户下拉刷新中，只有这时显示下拉的转圈 */
    val pulling: Boolean get() = pulled != null && loading.running

    /** 登录着的账号打开这一页、换了账号时调用：对话和通知还没取过的取一次，上一次没取完的不要了 */
    fun open() {
        pulled = null
        error = null
        loading.restart {
            chats.ensureLoaded()
            notices.ensureLoaded()
        }
    }

    /** 下拉刷新：重新取一遍。已经都有内容时没取到，内容不动，在 toasts 里提示一句 */
    fun pull(toasts: ToastState) {
        pulled = toasts
        error = null
        loading.start {
            chats.refresh()
            notices.refresh()
        }
    }

    private fun onFailed(reason: String) {
        val toasts = pulled
        if (toasts != null && chats.conversations.value != null && notices.lists.value.loaded) toasts.show(Toast.failed(reason)) else error = reason
    }
}
