package com.coderzoe.seekx.data

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** 本机存的缓存：图片、网页自己的缓存（站点和验证框的脚本、样式这些）、通知里存的楼层内容、浏览历史、搜索历史和草稿，所有账号的一起算；登录状态（Cookie 和站点令牌）、记住的账号密码、图床密钥、设置和屏蔽的帖子不算 */
class LocalCache internal constructor(
    private val context: Context,
    private val images: SiteImages,
    private val webViews: WebViews,
    private val snippets: FloorSnippets,
    private val history: History,
    private val searchHistory: SearchHistory,
    private val drafts: Drafts,
) {
    /** 一共占多少字节 */
    suspend fun bytes(): Long =
        withContext(Dispatchers.IO) { images.storedBytes(context) + webViews.cachedBytes() } + snippets.storedBytes() + history.storedBytes() + searchHistory.storedBytes() + drafts.storedBytes()

    /** 全部清掉 */
    suspend fun clear() {
        withContext(Dispatchers.Main) { webViews.clearCache() }
        withContext(Dispatchers.IO) { images.clear(context) }
        snippets.clearAll()
        history.clearAll()
        searchHistory.clearAll()
        drafts.clearAll()
    }
}
