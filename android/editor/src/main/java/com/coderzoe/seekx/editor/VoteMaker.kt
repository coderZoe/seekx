package com.coderzoe.seekx.editor

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.Votes
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.CoroutineScope

/** 在正文里插入投票：先在站点创建，拿到编号后插到光标处。创建后不能修改 */
internal class VoteMaker(private val votes: Votes, scope: CoroutineScope) {
    private val work = Work(scope, Throwable::userMessage) { error = it }

    val creating: Boolean get() = work.running

    /** 上一次没建成的原因，再建时清掉 */
    var error by mutableStateOf<String?>(null)
        private set

    /** 建好的次数，每建好一个加一。投票页看到它变了就关掉 */
    var created by mutableIntStateOf(0)
        private set

    internal fun create(text: TextFieldState, title: String, multiple: Boolean, isPublic: Boolean, options: List<String>) = work.start {
        error = null
        val id = votes.create(title.trim(), multiple, isPublic, options.map { it.trim() })
        text.insertSnippet(NodeSeek.voteSnippet(id))
        created++
    }
}
