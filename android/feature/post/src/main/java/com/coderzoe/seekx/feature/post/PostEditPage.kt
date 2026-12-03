package com.coderzoe.seekx.feature.post

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.coderzoe.seekx.editor.EditorPage
import com.coderzoe.seekx.editor.EditorTools
import com.coderzoe.seekx.editor.FeeAlert
import com.coderzoe.seekx.editor.PostOptionRow
import com.coderzoe.seekx.editor.PostTitleField
import com.coderzoe.seekx.editor.ReadLimitChip
import com.coderzoe.seekx.editor.StartFocus
import com.coderzoe.seekx.ui.RisingLayer

/** 编辑主楼的整页：从底部升起盖满整屏，标题填好原来的，光标在正文末尾，工具栏上方是阅读限制的胶囊，改成私有前先确认扣费 */
@Composable
internal fun PostEditPage(editor: PostEditor, tools: EditorTools) {
    val editing = editor.editing
    RisingLayer(editing) { current ->
        val readLimits by editor.readLimits.collectAsStateWithLifecycle()
        EditorPage(
            session = current.session,
            open = editing != null,
            tools = tools,
            submitting = editor.submitting,
            onSubmit = editor::submit,
            onClose = editor::close,
            toasts = editor.toasts,
            header = { PostTitleField(current.title, it) },
            accessory = { PostOptionRow { ReadLimitChip(current.readLimit, readLimits) { current.readLimit = it } } },
            startFocus = StartFocus.Content,
        )
    }
    FeeAlert(editor.fee)
}
