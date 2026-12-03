package com.coderzoe.seekx.editor

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.runtime.snapshotFlow
import com.coderzoe.seekx.data.Draft
import com.coderzoe.seekx.data.DraftTarget
import com.coderzoe.seekx.data.Drafts
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.launch

/** 编辑框的草稿：先把上次没发出去的（没有时是编辑的原文 original）填进还空着的 title 和 text，之后随写随存 */
@OptIn(FlowPreview::class)
class DraftKeeper(
    private val drafts: Drafts,
    private val target: DraftTarget,
    private val title: TextFieldState?,
    private val text: TextFieldState,
    private val original: Draft?,
    scope: CoroutineScope,
) {
    private val filled = CompletableDeferred<Unit>()
    private var done = false
    private val job = scope.launch {
        fill(drafts.offered(target, original) ?: original)
        filled.complete(Unit)
        snapshotFlow { current() }.drop(1).debounce(DRAFT_SAVE_DELAY_MS).collect { save(it) }
    }

    /** 等草稿填进编辑框，打开编辑框之前调用 */
    suspend fun awaitFilled() = filled.await()

    /** 马上存，不等停下输入 */
    fun flush() = save(current())

    /** 关掉了、没发出去：马上存，之后不再存 */
    fun close() {
        flush()
        stop()
    }

    /** 发出去了：删掉草稿，之后不再存 */
    fun sent() {
        stop()
        drafts.remove(target)
    }

    private fun stop() {
        done = true
        job.cancel()
        filled.cancel()
    }

    private fun fill(draft: Draft?) {
        if (draft == null || text.text.isNotEmpty() || title?.text?.isNotEmpty() == true) return
        title?.setTextAndPlaceCursorAtEnd(draft.title.orEmpty())
        text.setTextAndPlaceCursorAtEnd(draft.content)
    }

    private fun save(draft: Draft) {
        if (filled.isCompleted && !done) drafts.save(target, draft, original)
    }

    private fun current() = Draft(title?.text?.toString(), text.text.toString())
}
