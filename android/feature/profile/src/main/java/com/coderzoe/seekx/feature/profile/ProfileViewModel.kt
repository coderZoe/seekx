package com.coderzoe.seekx.feature.profile

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.coderzoe.seekx.core.MemberComment
import com.coderzoe.seekx.core.MemberPost
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.PagedList
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastState
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.launch

/** 一个用户主页的数据：用户信息，主题帖和评论两个列表；进来时向站点核对一次他的头像；是自己的主页时，资料改过就重新取用户信息 */
internal class ProfileViewModel(private val forum: Forum, private val uid: Long, name: String?) : ViewModel() {
    private val members = forum.members
    val toasts = ToastState()
    val blocking = BlockButtons(forum.blocks, viewModelScope, forum.actionScope) { toasts.show(Toast.failed(it)) }

    val member = MemberState(members, viewModelScope, forum.actionScope, uid, name) { toasts.show(Toast.failed(it)) }.also { it.load() }

    init {
        viewModelScope.launch { members.refreshAvatar(uid) }
        viewModelScope.launch { forum.myProfile.changes.filter { forum.login.session.value.isMe(uid) }.collect { member.load() } }
    }

    val posts = PagedList<MemberPost, Int>(viewModelScope, Throwable::userMessage, MemberPost::postId) { page -> members.posts(uid, page) }
    val comments = PagedList<MemberComment, Int>(viewModelScope, Throwable::userMessage, { it.postId to it.floor }) { page -> members.comments(uid, page) }

    /** 下拉刷新中。第一次打开时取用户信息不算，那时页面上还没有内容可刷新 */
    val refreshing: Boolean
        get() = (member.loading && member.member != null) || posts.refreshing || comments.refreshing

    /** 正在给这个人转账，面板开着时不为 null */
    var transfer by mutableStateOf<TransferState?>(null)
        private set

    fun openTransfer() {
        if (transfer != null) return
        transfer = TransferState(forum.wallet, viewModelScope, forum.actionScope, uid) { amount ->
            toasts.show(Toast.done("已转账 $amount 星辰"))
            member.load()
        }
    }

    /** 面板收起了 */
    fun closeTransfer() {
        transfer?.close()
        transfer = null
    }

    /** 下拉刷新：重新取用户信息，打开过的列表重新取第 1 页 */
    fun refresh() {
        member.load()
        posts.refresh(toasts)
        comments.refresh(toasts)
    }
}
