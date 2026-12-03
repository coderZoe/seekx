package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.VoteInfo
import com.coderzoe.seekx.core.VoteOption
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.MetaText
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.ProgressBar
import com.coderzoe.seekx.ui.Spinner
import com.coderzoe.seekx.ui.TickBox
import com.coderzoe.seekx.ui.TickCircle
import com.coderzoe.seekx.ui.solidButton
import kotlin.math.roundToInt

private val CARD_SHAPE = RoundedCornerShape(12.dp)
private const val VOTERS_SHOWN = 8

/** 帖子里的投票，和网页一样：没投过时可以选择并提交（提交前确认一次），投过或已锁定后显示每项的比例和票数，公开投票还显示投票人；canVote 为 false 时只列出选项和结果 */
@Composable
internal fun VoteCard(id: Long, votes: PostVotes, canVote: Boolean) {
    val state = votes.state(id)
    var confirming by remember { mutableStateOf(false) }
    LaunchedEffect(id) { votes.load(id) }
    Surface(shape = CARD_SHAPE, color = MaterialTheme.colorScheme.surfaceContainerLow, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            val info = state.info
            when {
                info != null -> VoteContent(info, state, canVote, onChoose = { votes.choose(id, it) }, onSubmit = { confirming = true })
                state.error != null -> Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                    MetaText(state.error)
                    PlainTextButton("重试", { votes.load(id) })
                }
                else -> Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Spinner() }
            }
            MetaText(footer(id, info), modifier = Modifier.align(Alignment.CenterHorizontally))
        }
    }
    if (confirming) {
        Alert(
            onDismiss = { confirming = false },
            title = "确认提交投票？",
            message = "提交后不可修改",
            actions = listOf(
                DialogAction("不同意") {},
                DialogAction("同意") { votes.submit(id) },
            ),
        )
    }
}

@Composable
private fun ColumnScope.VoteContent(info: VoteInfo, state: VoteState, canVote: Boolean, onChoose: (Long) -> Unit, onSubmit: () -> Unit) {
    val showResult = info.voted || info.locked
    Text(
        text = info.title,
        style = MaterialTheme.typography.titleMedium,
        textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth(),
    )
    info.options.forEach { option ->
        OptionRow(
            option = option,
            multiple = info.multiple,
            selected = option.chosen || option.id in state.selection,
            choosable = canVote,
            enabled = canVote && !showResult && !state.submitting,
            total = info.totalVotes,
            showResult = showResult,
            showVoters = info.isPublic,
            onClick = { onChoose(option.id) },
        )
    }
    if (canVote && !showResult) {
        CapsuleButton(
            "提交投票",
            onSubmit,
            Modifier.align(Alignment.CenterHorizontally),
            look = MaterialTheme.colorScheme.solidButton,
            enabled = state.selection.isNotEmpty(),
            busy = state.submitting,
        )
    }
}

/** 一个选项。choosable 为 false 时前面没有单选或多选框，enabled 为 false 时点了没反应 */
@Composable
private fun OptionRow(
    option: VoteOption,
    multiple: Boolean,
    selected: Boolean,
    choosable: Boolean,
    enabled: Boolean,
    total: Int,
    showResult: Boolean,
    showVoters: Boolean,
    onClick: () -> Unit,
) {
    val choose = if (multiple) {
        Modifier.toggleable(value = selected, enabled = enabled, role = Role.Checkbox) { onClick() }
    } else {
        Modifier.selectable(selected = selected, enabled = enabled, role = Role.RadioButton, onClick = onClick)
    }
    Row(Modifier.fillMaxWidth().then(choose), verticalAlignment = Alignment.CenterVertically) {
        if (choosable) {
            if (multiple) TickBox(selected, enabled = enabled) else TickCircle(selected, enabled = enabled)
            Spacer(Modifier.width(10.dp))
        }
        Column(Modifier.weight(1f).padding(vertical = 6.dp)) {
            Text(option.text, style = MaterialTheme.typography.bodyMedium)
            val count = option.count
            if (showResult && count != null) {
                val share = if (total == 0) 0f else count.toFloat() / total
                Spacer(Modifier.height(6.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    ProgressBar(share, Modifier.weight(1f))
                    Spacer(Modifier.width(8.dp))
                    MetaText("${(share * 100).roundToInt()}%  $count 票")
                }
                if (showVoters && option.voters.isNotEmpty()) {
                    Spacer(Modifier.height(6.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        option.voters.take(VOTERS_SHOWN).forEach { Avatar(it, 20.dp) }
                    }
                }
            }
        }
    }
}

/** 和网页底部那行一样：投票编号、公开还是匿名、是否锁定 */
private fun footer(id: Long, info: VoteInfo?): String {
    val kind = when {
        info == null -> ""
        info.isPublic -> "（公开投票${if (info.locked) "，已锁定" else ""}）"
        else -> "（匿名投票${if (info.locked) "，已锁定" else ""}）"
    }
    return NodeSeek.voteLink(id) + kind
}
