package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.time.Instant

/** 管理记录关联的帖子：floor 为 0 时是主帖，否则是那一层的评论 */
data class RulingFloor(val postId: Long, val floor: Int)

/** 管理记录的一条，照网页管理记录页的一行：target 是被管的人，floor 是关联的帖子或评论（只管人时为 null），actions 是"动作"那几行，admin 是管理员 */
data class Ruling(
    val id: Long,
    val target: SiteUser,
    val floor: RulingFloor?,
    val actions: List<String>,
    val admin: SiteUser,
    val time: Instant?,
)

/** 网页的管理记录页（/ruling）：从新到旧一页页取，"动作"照网页的 formatAction 拼 */
internal object Rulings {
    /** 每页的条数 */
    private const val PER_PAGE = 20

    /** 网页最多翻到第 100 页 */
    private const val MAX_PAGES = 100

    /** 没有关联帖子时 post_id 是这个数 */
    private const val NO_POST = -1L

    fun url(page: Int) = siteApi("/api/admin/ruling/page-$page")

    /** 第 page 页，取不到时的原因用站点的原话，站点没说时照网页写"获取失败"；版块名从 categories 里找 */
    fun page(text: String, page: Int, categories: List<Category>): Page<Ruling, Int> {
        val json = Responses.accepted(text, refused = "获取失败")
        val records = json.items("data").mapNotNull { ruling(it, categories) }
        val total = json.int("total") ?: 0
        return numberedPage(records, page, minOf(MAX_PAGES, (total + PER_PAGE - 1) / PER_PAGE))
    }

    private fun ruling(item: JsonObject, categories: List<Category>): Ruling? {
        val id = item.long("id") ?: return null
        val request = item.str("request")?.let(::parseJsonObject) ?: JsonObject(emptyMap())
        return Ruling(
            id = id,
            target = SiteUser(item.long("target_member_id"), item.str("target_member_name")),
            floor = item.long("post_id")?.takeIf { it != NO_POST }?.let { RulingFloor(it, item.int("floor_index") ?: 0) },
            actions = actions(request, categories),
            admin = SiteUser(item.long("admin_member_id"), item.str("admin_member_name")),
            time = item.time("created_at"),
        )
    }

    /** 管理员这次做了什么，一件一行，先后和字照网页 */
    private fun actions(request: JsonObject, categories: List<Category>): List<String> = buildList {
        (request["coin"] as? JsonObject)?.let { coin ->
            add("因“${jsText(coin["reason"])}”被${signed(coin["coin_diff"])}鸡腿")
        }
        (request["stardust"] as? JsonObject)?.let { stardust -> add("${signed(stardust["stardust_diff"])}星辰币") }
        (request["postSummary"] as? JsonObject)?.let { summary ->
            if (summary.truthy("title")) add("标题被改为${jsText(summary["title"])}")
            if (summary.truthy("category")) {
                val key = jsText(summary["category"])
                add("移动到 ${categories.firstOrNull { it.key == key }?.name ?: key} 版块")
            }
            if ("rank" in summary) add("阅读权限被改为${jsText(summary["rank"])}")
            if ("locked" in summary) add(if (summary.truthy("locked")) "锁定修改" else "解锁修改")
            if ("award" in summary) add(if (summary.truthy("award")) "设为推荐阅读" else "取消设为推荐阅读")
        }
        (request["hideComment"] as? JsonObject)?.let { hide ->
            val wholeUser = (request["target"] as? JsonObject)?.truthy("uid") == true
            val scope = if (wholeUser) "全部" else ""
            val prefix = if (wholeUser) "用户被" else ""
            add(prefix + if (hide.truthy("status")) "隐藏${scope}内容" else "取消隐藏${scope}内容")
        }
        (request["pinComment"] as? JsonObject)?.let { pin -> add(if (pin.truthy("status")) "置顶评论" else "取消置顶评论") }
        (request["suspend"] as? JsonObject)?.let { suspend ->
            add("用户被" + if (suspend.truthy("status")) "禁言${jsText(suspend["value"])}天" else "取消禁言")
        }
    }

    /** 值拼进网页的字里时的样子：字符串是它本身，数和真假照写，null 写 null，没有写 undefined */
    private fun jsText(value: JsonElement?): String = (value as? JsonPrimitive)?.content ?: value?.toString() ?: "undefined"

    /** 网页在不小于 0 的数前面补"+"，负数自带减号 */
    private fun signed(value: JsonElement?): String {
        val negative = (value as? JsonPrimitive)?.content?.toDoubleOrNull()?.let { it < 0 } ?: false
        return (if (negative) "" else "+") + jsText(value)
    }
}
