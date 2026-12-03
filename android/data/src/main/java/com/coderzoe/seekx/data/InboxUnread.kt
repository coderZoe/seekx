package com.coderzoe.seekx.data

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn

/** 消息页上所有数字加起来，底部"消息"的角标用它：通知列表和系统通知没看过的条数，加上每个私信对方发来没看的条数，数不出几条的私信按 1 条算 */
class InboxUnread internal constructor(notices: Notices, chats: Chats, scope: CoroutineScope) {
    val count: StateFlow<Int> = combine(notices.lists, chats.conversations) { lists, conversations ->
        NoticeTab.entries.sumOf { lists.unread(it) } + conversations.orEmpty().sumOf { it.unread ?: 1 }
    }.stateIn(scope, SharingStarted.Eagerly, 0)
}
