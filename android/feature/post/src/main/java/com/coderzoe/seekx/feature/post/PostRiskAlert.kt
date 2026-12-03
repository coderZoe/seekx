package com.coderzoe.seekx.feature.post

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.MemberLevels
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/** 一楼正文下面的交易风险提醒，照网页：内容取到后按楼主现在的等级查一次，关掉以后这次打开不再显示 */
internal class PostRiskAlert(levels: MemberLevels, feed: PostFeed, scope: CoroutineScope) {
    /** 要显示的提醒，不用提醒或者关掉了时为 null */
    var text by mutableStateOf<String?>(null)
        private set

    init {
        scope.launch {
            val content = snapshotFlow { feed.content }.first { it.loaded }
            val uid = content.op?.uid ?: return@launch
            if (!NodeSeek.checksOpLevel(content.category)) return@launch
            val level = levels.fresh(uid) ?: return@launch
            text = NodeSeek.postRiskAlert(content.category, level)
        }
    }

    fun dismiss() {
        text = null
    }
}
