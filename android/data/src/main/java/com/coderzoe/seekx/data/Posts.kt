package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.PostListPage
import com.coderzoe.seekx.core.PostPage
import com.coderzoe.seekx.core.SiteAddress
import com.coderzoe.seekx.core.Sort

/** 帖子：首页和分区的列表、推荐阅读、搜索、帖子的一页。这些都是站点页面，页面带的信息交给 [PageInfoReader] */
class Posts internal constructor(
    private val site: SiteClient,
    private val sessionStore: SessionStore,
    private val pageInfo: PageInfoReader,
    private val searches: SearchPacing,
) {
    /** 帖子列表的一页，category 为 null 时是首页；page 是上一页给的 next，第一页不传 */
    suspend fun list(category: String?, sort: Sort, page: Int? = null): PostListPage {
        val number = page ?: NodeSeek.FIRST_PAGE
        return listPage(NodeSeek.listUrl(category, number, sort), number)
    }

    /** 推荐阅读（站点的精品帖）的一页；page 是上一页给的 next，第一页不传 */
    suspend fun award(sort: Sort, page: Int? = null): PostListPage {
        val number = page ?: NodeSeek.FIRST_PAGE
        return listPage(NodeSeek.awardUrl(number, sort), number)
    }

    /**
     * 搜索结果的一页，category 为 null 时搜全部分区，未登录时抛出 [LoginRequiredException]；page 是上一页给的 next，第一页不传。
     * 和找人共用站点的搜索限速（[SearchPacing]），离上次搜索太近时先等够
     */
    suspend fun search(query: String, category: String?, page: Int? = null): PostListPage {
        sessionStore.requireUser("登录后才能搜索")
        val number = page ?: NodeSeek.FIRST_PAGE
        return searches.search { listPage(NodeSeek.searchUrl(query, category, number), number) }
    }

    /** 帖子的第 page 页 */
    suspend fun page(postId: Long, page: Int): PostPage {
        val sentAt = sessionStore.logins
        return site.read(NodeSeek.postUrl(postId, page)) { html ->
            pageInfo.read(html, sentAt)
            NodeSeek.parsePost(html) ?: throw PageGone("帖子不存在")
        }
    }

    private suspend fun listPage(address: SiteAddress.Page, page: Int): PostListPage {
        val sentAt = sessionStore.logins
        return site.read(address) { html ->
            pageInfo.read(html, sentAt)
            NodeSeek.parsePostList(html, page)
        }
    }
}
