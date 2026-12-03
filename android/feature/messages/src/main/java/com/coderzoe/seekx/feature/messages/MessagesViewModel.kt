package com.coderzoe.seekx.feature.messages

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.coderzoe.seekx.data.Chats
import com.coderzoe.seekx.data.Notices
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Work

/** 消息页。对话和通知由 [Chats]、[Notices] 保持最新，这里只在还没取过时取一次，以及用户下拉时重新取 */
internal class MessagesViewModel(private val notices: Notices, private val chats: Chats) : ViewModel() {
    var error by mutableStateOf<String?>(null)
        private set
    private val loading = Work(viewModelScope, Throwable::userMessage) { error = it }
    private var pulled by mutableStateOf(false)

    /** 用户下拉刷新中，只有这时显示下拉的转圈 */
    val pulling: Boolean get() = pulled && loading.running

    /** 页面显示时调用，对话和通知还没取过的取一次 */
    fun open() {
        pulled = false
        loading.start {
            error = null
            chats.ensureLoaded()
            notices.ensureLoaded()
        }
    }

    fun pull() {
        pulled = true
        load()
    }

    private fun load() = loading.start {
        error = null
        chats.refresh()
        notices.refresh()
    }
}
