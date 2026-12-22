package com.coderzoe.seekx.feature.newpost

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.coderzoe.seekx.core.Category
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.ReadLimit
import com.coderzoe.seekx.data.DraftTarget
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.editor.DraftKeeper
import com.coderzoe.seekx.editor.EditorSession
import com.coderzoe.seekx.editor.EditorTools
import com.coderzoe.seekx.editor.FeeConfirm
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.stateIn

/** 发出去的新帖：postId 认不出时为 null */
internal class PublishedPost(val postId: Long?, val title: String)

/** 发帖页：标题和正文接着这个账号的发帖草稿写，板块先选 categoryKey（首页正在看的分区），点发布照网页的顺序检查再发 */
internal class NewPostViewModel(forum: Forum, categoryKey: String?) : ViewModel() {
    private val newPosts = forum.newPosts

    val title = TextFieldState()
    private val content = TextFieldState()

    /** 编辑的正文：顶栏不写标题，新帖还没有 ID */
    val session = EditorSession(title = "", text = content, postId = null)
    val tools = EditorTools(forum, viewModelScope)

    val categories: StateFlow<List<Category>> = forum.categories.postable.stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())
    val readLimits: StateFlow<List<ReadLimit?>> = forum.newPosts.readLimits

    /** 选中的板块的代号，在 [categories] 里找到才算选了 */
    var categoryKey by mutableStateOf(categoryKey)
    var readLimit by mutableStateOf<ReadLimit?>(null)

    /** 发内版前的扣费确认 */
    val fee = FeeConfirm()

    val toasts = ToastState()

    /** 发出去以后不为 null，页面收起并打开新帖子 */
    var published by mutableStateOf<PublishedPost?>(null)
        private set

    private val sending = Work(forum.actionScope, Throwable::userMessage) { toasts.show(Toast.failed(it)) }
    private val preparing = Work(viewModelScope, Throwable::userMessage) { toasts.show(Toast.failed(it)) }

    val submitting: Boolean get() = sending.running

    private val keeper = DraftKeeper(forum.drafts, DraftTarget.NewPost, title, content, original = null, viewModelScope)

    init {
        prepare()
    }

    /** 还不知道有哪些板块时取，打开页面和打开选板块的面板时调用 */
    fun prepare() = preparing.start(newPosts::prepare)

    fun category(categories: List<Category>): Category? = categories.firstOrNull { it.key == categoryKey }

    fun submit() {
        val chosen = category(categories.value)
        val problem = NodeSeek.newPostProblem(title.text.toString(), chosen)
        if (problem != null) {
            toasts.show(Toast.hint(problem))
            return
        }
        val category = checkNotNull(chosen) { "没选板块时上面已经提示过" }
        fee.check(NodeSeek.newPostFee(category)) { publish(category) }
    }

    override fun onCleared() = keeper.flush()

    private fun publish(category: Category) = sending.start {
        val sentTitle = title.text.toString()
        val postId = newPosts.publish(sentTitle, category, readLimit, content.text.toString())
        keeper.sent()
        published = PublishedPost(postId, sentTitle)
    }
}
