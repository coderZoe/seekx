package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.ListEnd
import com.coderzoe.seekx.ui.ListLoading
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.ProgressNote
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.StatusAction
import com.coderzoe.seekx.ui.StatusView
import com.coderzoe.seekx.ui.TextBone

private val LIST_END_SPACE = 96.dp

/** 占位的楼层，每层几行正文、每行多长 */
private val FLOOR_BONES = listOf(
    listOf(1f, 1f, 1f, 0.62f),
    listOf(1f, 0.78f),
    listOf(1f, 0.4f),
    listOf(1f, 1f, 0.55f),
    listOf(0.7f),
    listOf(1f, 0.86f),
)

/** 列表最上面：前面还有页时显示正在加载，没取到时写原因、能重试 */
@Composable
internal fun PreviousStatus(error: LoadError?, onRetry: () -> Unit) {
    Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
        if (error == null) ListLoading() else ListNote(error.message, action = "重试".takeUnless { error.gone }, onAction = onRetry)
    }
}

/** 列表末尾：加载中、失败，或者到底了。点"已经到底了"重新取最后一页，看有没有新回复 */
@Composable
internal fun EndStatus(error: LoadError?, loading: Boolean, hasMoreAfter: Boolean, onRetry: () -> Unit, onReloadEnd: () -> Unit) {
    Box(Modifier.fillMaxWidth().padding(top = 16.dp, bottom = LIST_END_SPACE), contentAlignment = Alignment.Center) {
        when {
            error != null -> ListNote(error.message, action = "重试".takeUnless { error.gone }, onAction = onRetry)
            loading -> ListLoading()
            !hasMoreAfter -> ListEnd("已经到底了", onClick = onReloadEnd)
        }
    }
}

/** 只看楼主时列表的末尾：往后找时写正在找第几页，停下了写后面还有几页没找和"继续找" */
@Composable
internal fun OpEndStatus(
    error: LoadError?,
    loading: Boolean,
    paused: Boolean,
    content: PostContent,
    onRetry: () -> Unit,
    onSearchOn: () -> Unit,
    onReloadEnd: () -> Unit,
) {
    Box(Modifier.fillMaxWidth().padding(top = 16.dp, bottom = LIST_END_SPACE), contentAlignment = Alignment.Center) {
        when {
            error != null -> ListNote(error.message, action = "重试".takeUnless { error.gone }, onAction = onRetry)
            loading -> ProgressNote("正在往后找楼主的回复（第 ${content.lastPage + 1} / ${content.pageCount} 页）")
            paused -> ListNote("后面 ${content.pageCount - content.lastPage} 页还没找", action = "继续找", onAction = onSearchOn)
            !content.hasMoreAfter -> ListEnd("已经到底了", onClick = onReloadEnd)
        }
    }
}

/** 几层楼的占位，每层几行正文、每行多长照 [FLOOR_BONES] */
@Composable
internal fun FloorBones(withActions: Boolean) {
    Column { FLOOR_BONES.forEach { FloorBone(it, withActions) } }
}

/** 还没有内容时占满页面的状态：正在取时是楼层的占位，帖子不存在时只能返回，网络出错时可以重试 */
@Composable
internal fun PageStatus(
    error: LoadError?,
    loading: Boolean,
    title: String?,
    opensAtStart: Boolean,
    withActions: Boolean,
    onRetry: () -> Unit,
    onBack: () -> Unit,
) {
    when {
        error?.gone == true -> StatusView(
            icon = Icons.Outlined.Delete,
            title = "帖子不存在",
            detail = "可能已被删除，或者你没有查看权限",
            action = StatusAction("返回", onBack),
        )
        error != null -> StatusView(Icons.Outlined.Warning, "加载失败", detail = error.message, action = StatusAction("重试", onRetry))
        loading -> Skeleton {
            LazyColumn(Modifier.fillMaxSize(), userScrollEnabled = false) {
                if (opensAtStart) item { PostTitleBone(title) }
                items(FLOOR_BONES) { FloorBone(it, withActions) }
            }
        }
    }
}

/** 一层楼的占位：头部、几行正文、底部按钮，和真的楼层用同样的排版。lines 是每行正文的长度，withActions 见 [FloorFootBone] */
@Composable
private fun FloorBone(lines: List<Float>, withActions: Boolean) {
    Column(Modifier.padding(horizontal = 16.dp)) {
        FloorHeadBone()
        lines.forEach { TextBone(MaterialTheme.typography.bodyMedium, Modifier.fillMaxWidth(it)) }
        FloorFootBone(withActions)
    }
    FloorDivider()
}
