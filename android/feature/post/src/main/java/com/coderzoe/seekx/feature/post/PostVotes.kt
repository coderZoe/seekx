package com.coderzoe.seekx.feature.post

import androidx.compose.runtime.mutableStateMapOf
import com.coderzoe.seekx.core.VoteInfo
import com.coderzoe.seekx.data.Votes
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** 一个投票的显示状态。selection 是还没提交的选择 */
internal data class VoteState(
    val info: VoteInfo? = null,
    val error: String? = null,
    val selection: Set<Long> = emptySet(),
    val submitting: Boolean = false,
)

/** 帖子里的投票：第一次显示时取内容，选择后确认提交，提交后显示结果 */
internal class PostVotes(private val votes: Votes, private val scope: CoroutineScope, private val actions: Work) {
    private val states = mutableStateMapOf<Long, VoteState>()
    private val loading = mutableSetOf<Long>()

    fun state(id: Long): VoteState = states[id] ?: VoteState()

    /** 显示时调用，取到过或者正在取时不再取 */
    fun load(id: Long) {
        if (states[id]?.info != null || !loading.add(id)) return
        states[id] = state(id).copy(error = null)
        scope.launch {
            try {
                states[id] = state(id).copy(info = votes.load(id))
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                states[id] = state(id).copy(error = e.userMessage())
            } finally {
                loading.remove(id)
            }
        }
    }

    /** 单选时换成这一项，多选时勾上或去掉 */
    fun choose(id: Long, optionId: Long) {
        val current = state(id)
        val multiple = current.info?.multiple == true
        val selection = when {
            !multiple -> setOf(optionId)
            optionId in current.selection -> current.selection - optionId
            else -> current.selection + optionId
        }
        states[id] = current.copy(selection = selection)
    }

    /** 提交前界面已经确认过，提交后不能修改：站点收下了就是投上了，丢掉投票前的内容重新取结果；没收下时什么都不变 */
    fun submit(id: Long) {
        val current = state(id)
        if (current.selection.isEmpty() || current.submitting) return
        states[id] = current.copy(submitting = true)
        actions.launch {
            try {
                votes.cast(id, current.selection.toList())
            } catch (e: Exception) {
                states[id] = state(id).copy(submitting = false)
                throw e
            }
            states[id] = VoteState()
            load(id)
        }
    }
}
