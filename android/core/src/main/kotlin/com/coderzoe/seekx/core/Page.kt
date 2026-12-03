package com.coderzoe.seekx.core

/** 一页页取的内容里的一页：这一页的条目，和取下一页要带的 next，没有下一页时为 null */
interface Page<T, K : Any> {
    val items: List<T>
    val next: K?
}

/** 只有条目和下一页的一页 */
internal data class ItemsPage<T, K : Any>(override val items: List<T>, override val next: K?) : Page<T, K>

/** 按页码取的第 page 页，一共 pages 页 */
internal fun <T> numberedPage(items: List<T>, page: Int, pages: Int): Page<T, Int> = ItemsPage(items, (page + 1).takeIf { items.isNotEmpty() && it <= pages })

/** 按页码取、站点不说一共几页的第 page 页：取到空的一页就是没有了 */
internal fun <T> openEndedPage(items: List<T>, page: Int): Page<T, Int> = ItemsPage(items, (page + 1).takeIf { items.isNotEmpty() })
