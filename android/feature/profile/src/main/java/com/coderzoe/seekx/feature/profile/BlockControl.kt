package com.coderzoe.seekx.feature.profile

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.data.Blocks
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.ActionSheet
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.nameOrUid
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** 一个人屏蔽了没有：名单还没取到时不知道 */
internal enum class Blocked { Unknown, No, Yes }

/** 页面上屏蔽和解除屏蔽的按钮：自己读 [Blocks] 的名单；同一时间只改一个人，失败的原因交给 onError */
@Stable
internal class BlockButtons(private val blocks: Blocks, scope: CoroutineScope, actionScope: CoroutineScope, onError: (String) -> Unit) {
    private val work = Work(actionScope, Throwable::userMessage, onError)
    private var target by mutableStateOf<Long?>(null)
    private var list by mutableStateOf(blocks.list.value)

    init {
        scope.launch { blocks.list.collect { list = it } }
    }

    /** 正在改某个人 */
    val busy: Boolean get() = work.running

    fun stateOf(uid: Long?): Blocked = when (list.isBlocked(uid)) {
        true -> Blocked.Yes
        false -> Blocked.No
        null -> Blocked.Unknown
    }

    /** 正在改 uid 这个人 */
    fun changing(uid: Long?): Boolean = uid != null && busy && target == uid

    /** 知道屏蔽了没有时才能改；要屏蔽时还得知道名字，站点按名字屏蔽 */
    fun canChange(uid: Long?, name: String?): Boolean = when (stateOf(uid)) {
        Blocked.Yes -> true
        Blocked.No -> name != null
        Blocked.Unknown -> false
    }

    fun block(uid: Long, name: String) = change(uid) { blocks.block(uid, name) }

    fun unblock(uid: Long) = change(uid) { blocks.unblock(uid) }

    private fun change(uid: Long, action: suspend () -> Unit) {
        if (busy) return
        target = uid
        work.start(action)
    }
}

/** 主页上点了屏蔽或解除屏蔽之后从底部弹出的确认：屏蔽用红字，解除屏蔽不算危险操作用主色 */
@Composable
internal fun BlockConfirm(buttons: BlockButtons, uid: Long, name: String?, onDismiss: () -> Unit) {
    val blocked = when (buttons.stateOf(uid)) {
        Blocked.Yes -> true
        Blocked.No -> false
        Blocked.Unknown -> return
    }
    ActionSheet(
        title = if (blocked) "解除屏蔽 ${nameOrUid(name, uid)}？" else "屏蔽 ${nameOrUid(name, uid)}？",
        message = if (blocked) "这个人的帖子和评论会重新显示。" else "不再显示这个人的帖子和评论。",
        onDismiss = onDismiss,
        actions = listOf(
            DialogAction(if (blocked) "解除屏蔽" else "屏蔽", destructive = !blocked) {
                if (blocked) buttons.unblock(uid) else if (name != null) buttons.block(uid, name)
            },
        ),
    )
}
