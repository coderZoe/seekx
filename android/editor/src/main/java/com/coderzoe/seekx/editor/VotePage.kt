package com.coderzoe.seekx.editor

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.runtime.toMutableStateList
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.FormField
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.destructive

/** 一个选项的输入框和它的焦点 */
private class OptionField(initial: String = "") {
    val state = TextFieldState(initial)
    val focus = FocusRequester()
}

/** 页面重建时保存选项里的文字 */
private val OPTIONS_SAVER = listSaver<SnapshotStateList<OptionField>, String>(
    save = { options -> options.map { it.state.text.toString() } },
    restore = { texts -> texts.map(::OptionField).toMutableStateList() },
)

/** 插入投票的整页表单，照网页的投票编辑器：标题、选项、单选和公开投票，生成前确认一次 */
@Composable
internal fun VotePage(text: TextFieldState, votes: VoteMaker, onClose: () -> Unit) {
    val title = rememberTextFieldState()
    val options = rememberSaveable(saver = OPTIONS_SAVER) { mutableStateListOf(OptionField()) }
    var added by remember { mutableStateOf<OptionField?>(null) }
    var single by rememberSaveable { mutableStateOf(true) }
    var isPublic by rememberSaveable { mutableStateOf(true) }
    var problem by rememberSaveable { mutableStateOf<String?>(null) }
    var confirming by rememberSaveable { mutableStateOf(false) }
    val titleFocus = remember { FocusRequester() }

    fun check() {
        problem = NodeSeek.voteProblem(title.text.toString(), options.map { it.state.text.toString() })
        if (problem == null) confirming = true
    }

    val createdBefore = remember { votes.created }
    LaunchedEffect(votes.created) { if (votes.created != createdBefore) onClose() }

    InsertPage(title = "插入投票", onClose = onClose, action = "生成投票", onAction = ::check, actionBusy = votes.creating) {
        SectionLabel("标题")
        FormField(title, Modifier.focusRequester(titleFocus), placeholder = "请输入标题", keyboardOptions = nextOrDone(last = false))
        SectionLabel("选项")
        options.forEachIndexed { index, option ->
            key(option) {
                FormField(option.state, Modifier.focusRequester(option.focus), keyboardOptions = nextOrDone(last = index == options.lastIndex)) {
                    if (options.size > 1) {
                        PlainIconButton(onClick = { options.remove(option) }) {
                            Icon(Icons.Filled.Close, contentDescription = "删除这个选项", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            }
        }
        PlainTextButton("添加选项", { added = OptionField().also(options::add) }, icon = rememberVectorPainter(Icons.Filled.Add))
        SwitchRow("单选", single) { single = it }
        SwitchRow("公开投票", isPublic) { isPublic = it }
        (problem ?: votes.error)?.let { Text(it, color = MaterialTheme.colorScheme.destructive, style = MaterialTheme.typography.bodyMedium) }
    }

    LaunchedEffect(Unit) { titleFocus.requestFocus() }
    LaunchedEffect(added) { added?.focus?.requestFocus() }

    if (confirming) {
        val confirm = NodeSeek.voteConfirm
        Alert(
            onDismiss = { confirming = false },
            title = confirm.title,
            message = confirm.message,
            actions = listOf(
                DialogAction(confirm.cancel) {},
                DialogAction(confirm.confirm) {
                    votes.create(
                        text = text,
                        title = title.text.toString(),
                        multiple = !single,
                        isPublic = isPublic,
                        options = options.map { it.state.text.toString() },
                    )
                },
            ),
        )
    }
}
