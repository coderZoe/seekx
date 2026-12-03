package com.coderzoe.seekx.core

import kotlinx.serialization.json.put

/** 屏蔽名单，和网页设置里的"屏蔽用户"一致：整份取，按名字添加，按 uid 删除 */
internal object Blocks {
    private const val LIST_PATH = "/api/block-list/list"
    private const val ADD_PATH = "/api/block-list/add"
    private const val REMOVE_PATH = "/api/block-list/del"
    private const val MEMBERS = "data"

    val LIST_URL = siteApi(LIST_PATH)

    fun list(text: String): List<SiteUser> = Responses.accepted(text).items(MEMBERS).mapNotNull { item ->
        item.long("block_member_id")?.let { SiteUser(it, item.str("block_member_name")) }
    }

    fun addRequest(name: String) = SiteRequest(ADD_PATH, Requests.json { put("block_member_name", name) })

    fun removeRequest(uid: Long) = SiteRequest(REMOVE_PATH, Requests.json { put("block_member_id", uid) })
}
