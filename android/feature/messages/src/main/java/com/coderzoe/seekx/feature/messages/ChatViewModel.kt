package com.coderzoe.seekx.feature.messages

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.coderzoe.seekx.core.Chat
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.OutgoingMessage
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.editor.ImageUploads
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastState
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock


/** 和一个人的私信：先显示内存里的对话，每次显示时从站点取一次，之后跟着私信那边取到的新内容显示，对方发来的标为已读；发私信交给 [com.coderzoe.seekx.data.Chats]，发出去还没在对话里出现的另外显示 */
internal class ChatViewModel(private val forum: Forum, private val uid: Long) : ViewModel() {
    private val chats = forum.chats
    private val loading = Mutex()

    val chat: StateFlow<Chat?> = chats.chat(uid).stateIn(viewModelScope, SharingStarted.Eagerly, null)
    var error by mutableStateOf<String?>(null)
        private set
    val toasts = ToastState()

    /** 我发出去、还没在对话里出现的私信 */
    val outgoing: StateFlow<List<OutgoingMessage>> = chats.outgoing(uid).stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    /** 用户关掉了风险提醒，这次对话里不再显示 */
    var riskDismissed by mutableStateOf(false)
        private set
    val draft = TextFieldState()

    /** 开着 Markdown 时可以上传图片 */
    val uploads = ImageUploads(forum.images, viewModelScope)

    /** 格式工具展开没有，按账号记，和编辑面板的工具栏是同一个 */
    val editorChoices = forum.editorChoices

    /** 页面显示期间运行：先取一次，之后对方发来没看的都标成已读 */
    suspend fun watch() {
        load()
        chats.viewing(uid)
    }

    fun retry() {
        viewModelScope.launch { load() }
    }

    /** 把输入框里的字发出去，输入框清空 */
    fun send() {
        val text = draft.text.toString()
        if (text.isBlank() || forum.login.session.value.user == null) return
        chats.send(uid, text, editorChoices.chatMarkdown.value)
        draft.clearText()
    }

    fun resend(key: Long) = chats.resend(uid, key)

    fun discard(key: Long) = chats.discard(uid, key)

    fun dismissRisk() {
        riskDismissed = true
    }

    /** 从站点取一次，取到的内容由 [Chats] 存着，经 [Chats.chat] 显示出来 */
    private suspend fun load() = loading.withLock {
        try {
            chats.load(uid)
            error = null
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            if (chat.value == null) error = e.userMessage() else toasts.show(Toast.failed(e.userMessage()))
        }
    }
}
