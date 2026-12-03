package com.coderzoe.seekx.feature.messages

import com.coderzoe.seekx.data.NoticeTab

/** 通知列表的标题 */
internal val NoticeTab.title: String
    get() = when (this) {
        NoticeTab.Reactions -> "收到的赞和鸡腿"
        NoticeTab.Following -> "关注的人"
        NoticeTab.Comments -> "收到的评论和@"
        NoticeTab.System -> "系统通知"
    }
