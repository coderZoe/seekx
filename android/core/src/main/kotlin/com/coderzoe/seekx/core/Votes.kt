package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.add
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray

/** 帖子里的一个投票。voted 表示我投过了，这时站点才给每项的票数 */
data class VoteInfo(
    val id: Long,
    val title: String,
    val multiple: Boolean,
    val isPublic: Boolean,
    val locked: Boolean,
    val options: List<VoteOption>,
) {
    val voted: Boolean get() = options.any { it.chosen }

    val totalVotes: Int get() = options.sumOf { it.count ?: 0 }
}

/** count 只在投过之后才有；voters 是公开投票里投了这一项的人，只有前几位 */
data class VoteOption(val id: Long, val text: String, val chosen: Boolean, val count: Int?, val voters: List<Long>)

/** 投票的规则，和网页的投票脚本一致。投票接口都要带请求签名 */
internal object Votes {
    /** 创建前网页弹出的确认：标题、说明、取消和确定按钮上的字 */
    val CREATE_CONFIRM = Confirmation("确认创建投票？", "创建后不可修改", "不同意", "同意")

    private const val INFO_PATH = "/api/vote/info"
    private const val CAST_PATH = "/api/vote/voteforitem"
    private const val LINK_PREFIX = "nsapp://vote?id="
    private val LINK = Regex("^${Regex.escape(LINK_PREFIX)}(\\d+)$")

    /** 网页点"生成投票"时的检查：标题不能是空白，选项不能有空白的 */
    fun problem(title: String, options: List<String>): String? = when {
        title.isBlank() -> "标题不可以为空白"
        options.any { it.isBlank() } -> "不可以有空白选项"
        else -> null
    }

    fun infoUrl(id: Long) = siteApi("$INFO_PATH/$id", signed = true)

    /** 正文里投票链接对应的投票编号，不是投票链接时为 null */
    fun linkId(href: String): Long? = LINK.matchEntire(href)?.groupValues?.get(1)?.toLongOrNull()

    /** 投票的链接，正文里就是这样写的 */
    fun link(id: Long) = "$LINK_PREFIX$id"

    /** 投票插入正文的写法，两边带空格 */
    fun snippet(id: Long) = " ${link(id)} "

    fun createRequest(title: String, multiple: Boolean, isPublic: Boolean, options: List<String>) = SiteRequest(
        path = INFO_PATH,
        body = Requests.json {
            put("title", title)
            put("multiple", multiple)
            put("isPublic", isPublic)
            putJsonArray("items") { options.forEach { add(it) } }
        },
        signed = true,
    )

    fun castRequest(optionIds: List<Long>) = SiteRequest(
        path = CAST_PATH,
        body = Requests.json { putJsonArray("ids") { optionIds.forEach { add(it) } } },
        signed = true,
    )

    fun parseInfo(text: String): VoteInfo {
        val vote = Responses.accepted(text)["vote"] as? JsonObject ?: throw UnreadableReply()
        return VoteInfo(
            id = vote.long("id") ?: throw UnreadableReply(),
            title = vote.str("title").orEmpty(),
            multiple = vote.bool("multiple") ?: false,
            isPublic = vote.bool("isPublic") ?: false,
            locked = vote.bool("locked") ?: false,
            options = (vote["items"] as? JsonArray).orEmpty().filterIsInstance<JsonObject>().mapNotNull { item ->
                VoteOption(
                    id = item.long("vote_item_id") ?: return@mapNotNull null,
                    text = item.str("text").orEmpty(),
                    chosen = item.bool("voted") ?: false,
                    count = item.int("count"),
                    voters = (item["voters"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.content?.toLongOrNull() },
                )
            },
        )
    }

    /** 创建成功后的投票编号 */
    fun parseCreated(text: String): Long =
        (Responses.accepted(text)["vote"] as? JsonObject)?.long("id") ?: throw UnreadableReply()
}
