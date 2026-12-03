package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.intOrNull
import java.time.Instant

/** 鸡腿流水的一条：变动、变动后的余额、站点写的原因（原样显示）、时间 */
data class CoinRecord(val change: Int, val balance: Int, val reason: String, val time: Instant?)

/** 星辰流水的类型，名字和网页一致 */
enum class StardustKind(val label: String) {
    System("系统"),
    Admin("管理"),
    Transfer("转账"),
    Upvote("点赞"),
    BuyCode("购买邀请码"),
}

/** 星辰流水的一条：peer 是对方的 uid，kind 为 null 时是网页也不认识的类型，typeName 是站点原样的类型，change 为负是转出 */
data class StardustRecord(
    val id: Long,
    val peer: Long?,
    val kind: StardustKind?,
    val typeName: String,
    val change: Int,
    val balance: Int,
    val time: Instant?,
)

/** 鸡腿流水和星辰流水，和网页的账簿页、星辰记录页一致 */
internal object Ledgers {
    /** 鸡腿流水每页的条数 */
    private const val COINS_PER_PAGE = 20

    /** 网页的账簿页最多翻到第 100 页 */
    private const val MAX_COIN_PAGES = 100

    /** 网页的星辰记录页每次取 10 条 */
    private const val STARDUST_PER_PAGE = 10

    private val STARDUST_KINDS = mapOf(
        "system" to StardustKind.System,
        "admin" to StardustKind.Admin,
        "transfer" to StardustKind.Transfer,
        "upvote" to StardustKind.Upvote,
        "buyCode" to StardustKind.BuyCode,
    )

    fun coinsUrl(page: Int) = siteApi("/api/account/credit/page-$page")

    /** 第 page 页，每行是 [变动, 余额, 原因, …, 时间]，时间总在最后，和网页取法一致 */
    fun coins(text: String, page: Int): Page<CoinRecord, Int> {
        val json = Responses.accepted(text)
        val records = (json["data"] as? JsonArray).orEmpty().filterIsInstance<JsonArray>().mapNotNull { row ->
            val values = row.map { it as? JsonPrimitive }
            val change = values.getOrNull(0)?.intOrNull ?: return@mapNotNull null
            val balance = values.getOrNull(1)?.intOrNull ?: return@mapNotNull null
            val time = values.lastOrNull()?.takeIf { it.isString }?.content?.let(::parseInstant)
            CoinRecord(change, balance, values.getOrNull(2)?.takeIf { it.isString }?.content.orEmpty(), time)
        }
        val total = json.int("total") ?: 0
        return numberedPage(records, page, minOf(MAX_COIN_PAGES, (total + COINS_PER_PAGE - 1) / COINS_PER_PAGE))
    }

    /** uid 的星辰流水，before 是上一页给的游标，第一页为 null */
    fun stardustUrl(uid: Long, before: Long?) =
        siteApi("/api/stardust/list?count=$STARDUST_PER_PAGE&member_id=$uid" + before?.let { "&before_id=$it" }.orEmpty())

    /** 下一页要带的游标是这一页的 cursor */
    fun stardust(text: String): Page<StardustRecord, Long> {
        val json = Responses.accepted(text)
        val records = json.items("records").mapNotNull { item ->
            val type = item.str("type").orEmpty()
            val kind = STARDUST_KINDS[type]
            StardustRecord(
                id = item.long("id") ?: return@mapNotNull null,
                peer = item.long("peer_id")?.takeIf { it > 0 },
                kind = kind,
                typeName = kind?.label ?: type,
                change = item.int("diff") ?: return@mapNotNull null,
                balance = item.int("result") ?: 0,
                time = item.time("created_at"),
            )
        }
        return ItemsPage(records, json.long("cursor")?.takeIf { json.bool("exist_more") == true })
    }
}
