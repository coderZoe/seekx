package com.coderzoe.seekx.core

import java.net.URLEncoder

/** 帖子的网页：首页和分区的列表、推荐阅读、搜索、帖子的一页，以及楼层在哪一页，和网页一致 */
internal object Posts {
    /** 一页的楼层数，第 1 页另外多一层楼主（0 到 10 楼） */
    private const val FLOORS_PER_PAGE = 10
    private val PATH = Regex("^/post-(\\d+)-\\d+(?:\\?[^#]*)?(?:#(\\d+))?$")

    fun listUrl(category: String?, page: Int, sort: Sort): SiteAddress.Page {
        val path = if (category == null) "/page-$page" else "/categories/$category/page-$page"
        return sitePage("$path?sortBy=${sort.param}")
    }

    /** 推荐阅读（站点的精品帖）的一页，和网页的 /award 一样能按新评论、新帖子排 */
    fun awardUrl(page: Int, sort: Sort) = sitePage("/award/page-$page?sortBy=${sort.param}")

    /** 搜索结果的一页，category 为 null 时搜全部分区，和网页搜索框搜出来翻页的地址一样 */
    fun searchUrl(query: String, category: String?, page: Int): SiteAddress.Page {
        val within = category?.let { "&category=${URLEncoder.encode(it, "UTF-8")}" }.orEmpty()
        return sitePage("/search?q=${URLEncoder.encode(query, "UTF-8")}$within&page=$page")
    }

    /** 搜帖子能选的分区，和网页搜索框里的一样：页面配置里在首页"全部"里显示的那些 */
    fun searchCategories(all: List<Category>): List<Category> = all.filter { it.inHome }

    fun pageUrl(postId: Long, page: Int) = sitePage("/post-$postId-$page")

    fun pageOfFloor(floor: Int) = maxOf(floor - 1, 0) / FLOORS_PER_PAGE + 1

    fun lastFloorOfPage(page: Int) = page * FLOORS_PER_PAGE

    /** 帖子某一层的站内路径，和网页的楼层链接一样指向那一层所在的页 */
    fun floorPath(postId: Long, floor: Int) = "/post-$postId-${pageOfFloor(floor)}#$floor"

    /** 指向帖子的站内地址，别的地址为 null */
    fun link(url: String): SiteLink.Post? {
        val match = SiteLinks.path(url)?.let(PATH::matchEntire) ?: return null
        val postId = match.groupValues[1].toLongOrNull() ?: return null
        return SiteLink.Post(postId, match.groupValues[2].toIntOrNull())
    }
}
