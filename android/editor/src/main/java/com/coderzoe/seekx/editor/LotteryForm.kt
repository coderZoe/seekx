package com.coderzoe.seekx.editor

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.DateRange
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.coderzoe.seekx.core.LotteryDraw
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.ui.DateTimePanel
import com.coderzoe.seekx.ui.FieldBox
import com.coderzoe.seekx.ui.FormField
import com.coderzoe.seekx.ui.destructive
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId

/** 抽奖信息的表单，照网页抽奖页的"抽奖信息"：主题帖ID、开奖时间（毫秒）、奖品数目、起始楼层、楼层去重；problem 是上次生成没过检查时网页的原话 */
@Stable
class LotteryForm internal constructor(post: String, revealTime: Long, count: String, start: String, removeDuplicated: Boolean, problem: String?) {
    val post = TextFieldState(post)
    var revealTime by mutableLongStateOf(revealTime)
    val count = TextFieldState(count)
    val start = TextFieldState(start)
    var removeDuplicated by mutableStateOf(removeDuplicated)

    var problem by mutableStateOf(problem)
        private set

    /** 开奖时间的滚轮开着 */
    internal var picking by mutableStateOf(false)

    /** 照网页点"生成链接"时的检查：填好了返回这次抽奖，没填好时记下原因、返回 null */
    fun generate(): LotteryDraw? {
        val postText = post.text.toString()
        val countText = count.text.toString()
        val startText = start.text.toString()
        problem = NodeSeek.lotteryProblem(postText, countText, startText)
        return NodeSeek.lotteryDraw(postText, revealTime, countText, startText, removeDuplicated)
    }

    internal companion object {
        val Saver = listSaver<LotteryForm, Any?>(
            save = { listOf(it.post.text.toString(), it.revealTime, it.count.text.toString(), it.start.text.toString(), it.removeDuplicated, it.problem) },
            restore = { LotteryForm(it[0] as String, it[1] as Long, it[2] as String, it[3] as String, it[4] as Boolean, it[5] as String?) },
        )
    }
}

/** 记住一份抽奖表单，和网页一样开奖时间默认现在、起始楼层 1、勾上楼层去重；postId 是先填好的主题帖ID，没有时空着 */
@Composable
fun rememberLotteryForm(postId: Long?): LotteryForm = rememberSaveable(saver = LotteryForm.Saver) {
    LotteryForm(postId?.toString().orEmpty(), System.currentTimeMillis(), count = "", start = "1", removeDuplicated = true, problem = null)
}

/** 抽奖信息的几项，排在能滚动的表单里，最后是没过检查的原因；开奖时间点了打开滚轮 */
@Composable
fun ColumnScope.LotteryFields(form: LotteryForm) {
    SectionLabel("主题帖ID")
    FormField(form.post, keyboardOptions = nextOrDone(last = false, number = true))
    SectionLabel("开奖时间")
    TimeField(form.revealTime) { form.picking = true }
    SectionLabel("奖品数目")
    FormField(form.count, keyboardOptions = nextOrDone(last = false, number = true))
    SectionLabel("起始楼层")
    FormField(form.start, keyboardOptions = nextOrDone(last = true, number = true))
    SwitchRow("楼层去重", form.removeDuplicated) { form.removeDuplicated = it }
    form.problem?.let { Text(it, color = MaterialTheme.colorScheme.destructive, style = MaterialTheme.typography.bodyMedium) }

    if (form.picking) {
        DateTimePanel(
            title = "开奖时间",
            initial = LocalDateTime.ofInstant(Instant.ofEpochMilli(form.revealTime), ZoneId.systemDefault()),
            onDismiss = { form.picking = false },
            onDone = { chosen ->
                form.revealTime = chosen.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
                form.picking = false
            },
        )
    }
}

/** 开奖时间那一格：样子和输入框一样，写着本机时区的时间，后面一个日历图标，点了打开滚轮 */
@Composable
private fun TimeField(time: Long, onClick: () -> Unit) {
    FieldBox(onClickLabel = "选择开奖时间", onClick = onClick) {
        Text(NodeSeek.lotteryTimeText(time), style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        Icon(Icons.Outlined.DateRange, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
