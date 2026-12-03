package com.coderzoe.seekx.editor

import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.ToggleRow
import com.coderzoe.seekx.ui.solidButton

private val ROW_HEIGHT = 52.dp

/** 插入菜单里的工具：菜单里的名字和图标，和一个盖满整屏的生成页，生成的内容插到正文的光标处 */
internal enum class InsertTool(val label: String, @param:DrawableRes val icon: Int) {
    Vote("投票", R.drawable.ic_vote) {
        @Composable
        override fun Page(session: EditorSession, tools: EditorTools, onDone: () -> Unit) = VotePage(session.text, tools.voteMaker, onDone)
    },
    Receive("收款码", UiR.drawable.ic_stardust) {
        @Composable
        override fun Page(session: EditorSession, tools: EditorTools, onDone: () -> Unit) = ReceivePage(session.text, tools.payments, onDone)
    },
    Lottery("抽奖", R.drawable.ic_lottery) {
        override fun unavailableReason(session: EditorSession) = "先发帖获得帖子 ID，再编辑帖子插入抽奖信息".takeIf { session.postId == null }

        @Composable
        override fun Page(session: EditorSession, tools: EditorTools, onDone: () -> Unit) =
            LotteryPage(session.text, checkNotNull(session.postId) { "没有帖子 ID 时抽奖不能用，打不开生成页" }, onDone)
    };

    /** 这次编辑里不能用时的原因，能用时为 null */
    open fun unavailableReason(session: EditorSession): String? = null

    /** 生成页，onDone 回到正文 */
    @Composable
    abstract fun Page(session: EditorSession, tools: EditorTools, onDone: () -> Unit)
}

/** 插入工具的生成页：顶栏左边关闭和标题，下面是能滚动的表单，最下面是整行宽的按钮（action 是字，actionEnabled、actionBusy 是能不能点、在不在等），按返回关闭 */
@Composable
internal fun InsertPage(
    title: String,
    onClose: () -> Unit,
    action: String,
    onAction: () -> Unit,
    actionEnabled: Boolean = true,
    actionBusy: Boolean = false,
    form: @Composable ColumnScope.() -> Unit,
) {
    BackHandler(onBack = onClose)
    Surface(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            PageBar(title = title, onClose = onClose) {}
            Column(
                Modifier
                    .weight(1f)
                    .windowInsetsPadding(WindowInsets.ime.union(WindowInsets.navigationBars))
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp, vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                form()
                CapsuleButton(
                    action,
                    onAction,
                    Modifier.fillMaxWidth().padding(top = 16.dp, bottom = 8.dp),
                    size = ButtonSize.Large,
                    look = MaterialTheme.colorScheme.solidButton,
                    enabled = actionEnabled,
                    busy = actionBusy,
                )
            }
        }
    }
}

/** 表单里一项的名字，写在输入框上面 */
@Composable
internal fun SectionLabel(label: String) {
    Text(
        text = label,
        style = MaterialTheme.typography.titleSmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(top = 12.dp),
    )
}

/** 按键盘上的"下一项"跳到下面的输入框，最后一个是"完成"；number 是只填数字的，弹数字键盘 */
internal fun nextOrDone(last: Boolean, number: Boolean = false) = KeyboardOptions(
    keyboardType = if (number) KeyboardType.Number else KeyboardType.Unspecified,
    imeAction = if (last) ImeAction.Done else ImeAction.Next,
)

/** 一行开关，整行都能点 */
@Composable
internal fun SwitchRow(label: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    ToggleRow(checked, onChange, Modifier.fillMaxWidth().heightIn(min = ROW_HEIGHT)) {
        Text(label, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
    }
}
