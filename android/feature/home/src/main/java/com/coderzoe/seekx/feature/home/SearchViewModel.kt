package com.coderzoe.seekx.feature.home

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.coderzoe.seekx.core.MemberSummary
import com.coderzoe.seekx.core.PostSummary
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.SearchEntry
import com.coderzoe.seekx.data.SearchScope
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.PagedList
import com.coderzoe.seekx.ui.Work

/** 首页搜索：框里的字和搜什么、正在看哪次搜索的结果（帖子或人）、搜索历史在不在删除状态 */
internal class SearchViewModel(private val forum: Forum) : ViewModel() {
    var input by mutableStateOf("")
        private set

    var scope by mutableStateOf<SearchScope>(SearchScope.Posts())
        private set

    /** 正在看结果的那次搜索，null 是在打字、看搜索历史 */
    var shown by mutableStateOf<SearchEntry?>(null)
        private set

    /** 搜索历史在删除状态：每条带 ×，点条目不搜 */
    var editingHistory by mutableStateOf(false)

    val posts = PagedList<PostSummary, Int>(viewModelScope, Throwable::userMessage, PostSummary::id) { page ->
        val entry = shown ?: error("没有在看搜索结果")
        forum.posts.search(entry.query, (entry.scope as SearchScope.Posts).category, page)
    }

    /** 找到的人，null 是还没找过 */
    var members by mutableStateOf<List<MemberSummary>?>(null)
        private set
    var membersError by mutableStateOf<String?>(null)
        private set
    private val memberWork = Work(viewModelScope, Throwable::userMessage) { membersError = it }
    val membersLoading: Boolean get() = memberWork.running

    /** 打字；正在看结果时回到打字的样子 */
    fun edit(text: String) {
        input = text
        if (shown != null) backToTyping()
    }

    /** 按键盘上的搜索：搜框里去掉首尾空格的字，空的不搜 */
    fun submit() {
        val query = input.trim()
        if (query.isNotEmpty()) search(SearchEntry(query, scope))
    }

    /** 点搜索历史里的一条：把词和种类填回去直接搜 */
    fun pick(entry: SearchEntry) {
        input = entry.query
        scope = entry.scope
        search(entry)
    }

    /** 换搜什么；正在看结果时用同一个词按新的种类重搜 */
    fun choose(next: SearchScope) {
        scope = next
        shown?.let { search(SearchEntry(it.query, next)) }
    }

    fun retryMembers() {
        shown?.let(::findMembers)
    }

    /** 从结果回到打字、看搜索历史，框里的字留着 */
    fun backToTyping() {
        shown = null
        posts.restart()
    }

    fun removeHistory(entry: SearchEntry) = forum.searchHistory.remove(entry)

    fun clearHistory() {
        forum.searchHistory.clear()
        editingHistory = false
    }

    /** 关掉搜索：回到刚打开时的样子 */
    fun reset() {
        backToTyping()
        input = ""
        scope = SearchScope.Posts()
        editingHistory = false
        members = null
        membersError = null
    }

    private fun search(entry: SearchEntry) {
        forum.searchHistory.add(entry)
        editingHistory = false
        shown = entry
        when (entry.scope) {
            is SearchScope.Posts -> posts.restart()
            SearchScope.Users -> findMembers(entry)
        }
    }

    private fun findMembers(entry: SearchEntry) = memberWork.restart {
        members = null
        membersError = null
        members = forum.members.find(entry.query)
    }
}
