package com.coderzoe.seekx.feature.profile

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.core.Member
import com.coderzoe.seekx.data.Members
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.CoroutineScope

/** 一个用户的信息现在知道到哪一步 */
internal sealed interface MemberLookup {
    /** 还在取，一次都还没取到 */
    data object Waiting : MemberLookup

    data class Found(val member: Member) : MemberLookup

    /** 按名字没有找到这个人 */
    data object NotFound : MemberLookup

    /** 一次都没取到，reason 是给用户看的原因 */
    data class Failed(val reason: String) : MemberLookup
}

/** 取到的信息，还没取到、没取到或没有这个人时为 null */
internal val MemberLookup.member: Member? get() = (this as? MemberLookup.Found)?.member

/** 一个用户的信息和关注操作，卡片和主页共用：uid 为 null 时先按名字找人，name 为 null 时只知道 uid；已经有信息时再取失败、关注失败的原因交给 onFailure */
internal class MemberState(private val members: Members, scope: CoroutineScope, actionScope: CoroutineScope, uid: Long?, val name: String?, onFailure: (String) -> Unit) {
    var uid by mutableStateOf(uid)
        private set
    var lookup by mutableStateOf<MemberLookup>(MemberLookup.Waiting)
        private set
    val member: Member? get() = lookup.member

    private val loadWork = Work(scope, Throwable::userMessage) { reason ->
        if (member == null) lookup = MemberLookup.Failed(reason) else onFailure(reason)
    }
    private val followWork = Work(actionScope, Throwable::userMessage, onFailure)

    /** 正在取用户信息，下拉刷新时也是 */
    val loading: Boolean get() = loadWork.running
    val following: Boolean get() = followWork.running

    fun load() = loadWork.start {
        if (member == null) lookup = MemberLookup.Waiting
        val id = uid ?: name?.let { members.uidOf(it) }?.also { uid = it }
        lookup = if (id == null) MemberLookup.NotFound else MemberLookup.Found(members.load(id))
    }

    /** 关注或取消关注，成功后粉丝数跟着变 */
    fun toggleFollow() {
        val current = member ?: return
        followWork.start {
            members.setFollowed(current.uid, !current.followed)
            lookup = MemberLookup.Found(current.copy(followed = !current.followed, fans = current.fans + if (current.followed) -1 else 1))
        }
    }
}
