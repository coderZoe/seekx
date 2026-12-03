package com.coderzoe.seekx.core

import kotlinx.serialization.json.addJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray

/** 自定义首页版块，和网页设置页的"自定义首页版块"一致，一次改一个分区，提示用网页的原话 */
internal object HomeSections {
    private const val PATH = "/api/homepage"
    private const val CHOICES = "data"
    private const val LOAD_FAILED = "获取服务器端配置失败"
    private const val SAVE_FAILED = "更新服务器端配置失败"

    val URL = siteApi(PATH)

    /** 能选的分区和现在显不显示：回复里是我选过的分区（站点给的是 1 和 0），没选过的用分区的默认 */
    fun sections(text: String, categories: List<Category>): List<HomeSection> {
        val choices = Responses.accepted(text, LOAD_FAILED).items(CHOICES)
            .mapNotNull { item -> item.str("category")?.let { it to item.truthy("showInIndex") } }
            .toMap()
        return categories.filter { it.customizable }.map { HomeSection(it, choices[it.key] ?: it.inHome) }
    }

    fun request(category: String, shown: Boolean) = SiteRequest(
        PATH,
        Requests.json {
            putJsonArray(CHOICES) {
                addJsonObject {
                    put("category", category)
                    put("showInIndex", shown)
                }
            }
        },
    )

    fun saved(text: String) {
        Responses.accepted(text, SAVE_FAILED)
    }
}
