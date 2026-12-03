package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.Page
import com.coderzoe.seekx.core.Ruling

/** 站点的管理记录：从新到旧一页页取，要登录 */
class Rulings internal constructor(private val site: SiteClient, private val sessionStore: SessionStore, private val categories: Categories) {
    /** 管理记录的一页，page 是上一页给的 next，第一页不传；动作里的版块名照站点的分区列表写 */
    suspend fun page(page: Int? = null): Page<Ruling, Int> {
        sessionStore.requireUser("登录后才能看管理记录")
        categories.ensureKnown()
        val number = page ?: NodeSeek.FIRST_PAGE
        return site.read(NodeSeek.rulingsUrl(number)) { NodeSeek.parseRulings(it, number, categories.all.value) }
    }
}
