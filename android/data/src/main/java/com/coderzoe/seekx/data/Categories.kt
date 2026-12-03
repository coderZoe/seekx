package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.Category
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.map

/** 站点的分区：记住最近一个站点页面带的分区 */
class Categories internal constructor(private val site: SiteClient) {
    private val state = MutableStateFlow<List<Category>>(emptyList())

    /** 全部分区，和网页的分区列表一样；还没读到过站点页面时是空的 */
    val all: StateFlow<List<Category>> = state

    /** 发帖能选的分区 */
    val postable: Flow<List<Category>> = state.map(NodeSeek::postingCategories)

    /** 搜帖子能选的分区，和网页搜索框里的一样 */
    val searchable: Flow<List<Category>> = state.map(NodeSeek::searchCategories)

    /** 还不知道有哪些分区时取一页站点页面 */
    suspend fun ensureKnown() {
        if (state.value.isNotEmpty()) return
        site.read(NodeSeek.NEW_POST_PAGE, parse = NodeSeek::parsePageInfo)?.let { take(it.categories) }
    }

    internal fun take(categories: List<Category>) {
        if (categories.isNotEmpty()) state.value = categories
    }
}
