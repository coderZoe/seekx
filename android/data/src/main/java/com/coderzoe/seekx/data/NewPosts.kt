package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.Category
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.ReadLimit
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn

/** 发新帖，照网页发帖页。能选的板块见 [Categories.postable]，草稿见 [Drafts] */
class NewPosts internal constructor(private val site: SiteClient, private val categories: Categories, sessionStore: SessionStore, scope: CoroutineScope) {
    /** 发帖和编辑主楼时能选的阅读限制，跟着登录的账号的等级变 */
    val readLimits: StateFlow<List<ReadLimit?>> = sessionStore.session
        .map { NodeSeek.readLimitChoices(it.level) }
        .stateIn(scope, SharingStarted.Eagerly, NodeSeek.readLimitChoices(sessionStore.session.value.level))

    /** 打开发帖页时调：还不知道有哪些分区时取一页。站点拒绝时抛出 SiteRefusal */
    suspend fun prepare() = categories.ensureKnown()

    /** 发布，返回新帖的 id，认不出时为 null。站点拒绝时抛出 SiteRefusal */
    suspend fun publish(title: String, category: Category, readLimit: ReadLimit?, content: String): Long? =
        NodeSeek.parseNewPost(site.post(NodeSeek.newPostRequest(title, category.key, readLimit, content)))
}
