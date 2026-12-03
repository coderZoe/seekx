package com.coderzoe.seekx.core

import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.floor

/** 一个抽奖：抽哪个帖子、开奖时间（毫秒）、抽几个、从第几楼起、是否楼层去重 */
data class LotteryDraw(val postId: Long, val revealTime: Long, val count: Int, val start: Int, val removeDuplicated: Boolean)

/** 开奖时刻帖子里的一层：楼号、谁回的，站点没给名字时 name 为 null */
data class LotteryFloor(val floor: Int, val memberId: Long, val name: String?)

/** 中奖名单里的一行：number 是有效的第几名；被跳过的重复楼层也列出来，number 为 null */
data class LotteryEntry(val floor: LotteryFloor, val number: Int?)

/** 名单上方那句说的我中没中，text 是网页的原话 */
enum class LotteryOutcome(val text: String) {
    Won("恭喜中奖🎁"),
    Lost("谢谢参与😥"),
    LoggedOut("登录后在抽奖贴下评论后参与抽奖"),
}

/** 网页抽奖工具（/lucky，lucky.js）的规则：开奖链接、楼层名单、drand 随机数，以及打乱楼层取出中奖名单的算法，每一步都和网页一样 */
internal object Lottery {
    private const val PATH = "/lucky"
    private const val FLOORS_PATH = "/api/content/floor-data"
    private val LINK_PATH = Regex("^$PATH\\?(.*)$")

    /** drand 的公开随机数：这条链从这个秒数开始，每 30 秒出一个数，第几轮就是开奖时刻落在第几个 30 秒 */
    private const val DRAND_URL = "https://api.drand.sh/8990e7a9aaed2ffed73dbd7092123d6f289930540d7651336225dc172e51b2ce/public/"
    private const val DRAND_GENESIS_SECONDS = 1595431050L
    private const val DRAND_PERIOD_SECONDS = 30.0

    /** 开奖时间的写法，和网页的日期时间框一样 */
    private val TIME_FORMAT = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss")

    /** 开奖链接；网页链接里的 duplicate 和"楼层去重"相反，参数顺序和网页生成的一样 */
    fun link(draw: LotteryDraw): String = with(draw) {
        "${NodeSeek.BASE_URL}$PATH?post=$postId&time=$revealTime&count=$count&start=$start&duplicate=${!removeDuplicated}&mode=view"
    }

    /** 网页点"生成链接"时依次查的：主题帖ID、奖品数目、起始楼层，空着、不是数字都算没填，主题帖ID和奖品数目是 0 也算 */
    fun problem(post: String, count: String, start: String): String? = when {
        postOf(post) == null -> "主题帖ID未指定"
        countOf(count) == null -> "奖品数目未指定"
        startOf(start) == null -> "起始楼层未指定"
        else -> null
    }

    /** 生成页填的字过了检查时的这次抽奖，revealTime 是开奖时间的毫秒数；没填好时为 null（原因见 [problem]） */
    fun draw(post: String, revealTime: Long, count: String, start: String, removeDuplicated: Boolean): LotteryDraw? {
        val postId = postOf(post) ?: return null
        val gifts = countOf(count) ?: return null
        val first = startOf(start) ?: return null
        return LotteryDraw(postId, revealTime, gifts, first, removeDuplicated)
    }

    /** 开奖链接的 markdown 写法，插进正文的和网页"复制为markdown"复制的都是它 */
    fun snippet(draw: LotteryDraw): String = "[开奖链接](${link(draw)})"

    /** 照网页，开奖时间过了才开奖，now 是现在的毫秒数 */
    fun revealed(draw: LotteryDraw, now: Long): Boolean = now > draw.revealTime

    private fun postOf(text: String) = text.toLongOrNull()?.takeIf { it != 0L }

    private fun countOf(text: String) = text.toIntOrNull()?.takeIf { it != 0 }

    private fun startOf(text: String) = text.toIntOrNull()

    /** 正文里的开奖链接（站点写成相对地址 /lucky?...，也可能是完整地址）。网页只在 mode=view 时开奖，别的链接不算 */
    fun parse(url: String): LotteryDraw? {
        val query = SiteLinks.path(url)?.let(LINK_PATH::matchEntire)?.groupValues?.get(1) ?: return null
        val params = query.split("&").mapNotNull { pair -> pair.split("=", limit = 2).takeIf { it.size == 2 }?.let { it[0] to it[1] } }.toMap()
        if (params["mode"] != "view") return null
        return LotteryDraw(
            postId = params["post"]?.toLongOrNull() ?: return null,
            revealTime = params["time"]?.toLongOrNull() ?: return null,
            count = params["count"]?.toIntOrNull() ?: return null,
            start = params["start"]?.toIntOrNull() ?: return null,
            removeDuplicated = params["duplicate"] == "false",
        )
    }

    /** 开奖时刻这个帖子的楼层名单，看不到帖子时站点会拒绝 */
    fun floorsUrl(draw: LotteryDraw) = siteApi("$FLOORS_PATH?postId=${draw.postId}&time=${draw.revealTime}")

    /** 楼层名单，站点拒绝时用它的原话，没给原因时照网页写"获取楼层信息失败" */
    fun floors(text: String): List<LotteryFloor> = Responses.accepted(text, refused = "获取楼层信息失败").items("data").mapNotNull { item ->
        LotteryFloor(
            floor = item.int("floor_id") ?: return@mapNotNull null,
            memberId = item.long("member_id") ?: return@mapNotNull null,
            name = item.str("member_name"),
        )
    }

    /** 开奖时刻对应的那一轮 drand 随机数的地址 */
    fun randomnessUrl(draw: LotteryDraw): String {
        val round = floor((draw.revealTime / 1000.0 - DRAND_GENESIS_SECONDS) / DRAND_PERIOD_SECONDS).toLong()
        return "$DRAND_URL$round"
    }

    /** drand 回复里的随机数，一串十六进制字符 */
    fun randomness(text: String): String =
        parseJsonObject(text)?.str("randomness")?.takeIf { it.isNotEmpty() } ?: throw UnreadableReply()

    /** 开奖，和网页一样：去重后用随机数打乱名单，依次取出够数的有效楼层，按楼号排好编号 */
    fun draw(draw: LotteryDraw, floors: List<LotteryFloor>, randomness: String): List<LotteryEntry> {
        val seen = mutableSetOf<Long>()
        val duplicate = floors.mapIndexed { index, floor -> index >= draw.start && !seen.add(floor.memberId) }
        val taken = mutableListOf<Pair<LotteryFloor, Boolean>>()
        var valid = 0
        for (index in shuffledOrder(randomness, floors.size)) {
            if (valid >= draw.count) break
            val floor = floors[index]
            if (floor.floor < draw.start) continue
            val counts = !(duplicate[index] && draw.removeDuplicated)
            if (counts) valid++
            taken += floor to counts
        }
        val sorted = taken.sortedBy { it.first.floor }.dropLastWhile { !it.second }
        var number = 0
        return sorted.map { (floor, counts) -> LotteryEntry(floor, if (counts) ++number else null) }
    }

    /** 我中没中：名单里有我有效的一层才算中，只有被跳过的重复楼层不算；没登录时 me 为 null */
    fun outcome(entries: List<LotteryEntry>, me: Long?): LotteryOutcome = when {
        me == null -> LotteryOutcome.LoggedOut
        entries.any { it.floor.memberId == me && it.number != null } -> LotteryOutcome.Won
        else -> LotteryOutcome.Lost
    }

    /** 开奖时间（毫秒）按 zone 这个时区写成网页的样子 */
    fun timeText(revealTime: Long, zone: ZoneId): String = Instant.ofEpochMilli(revealTime).atZone(zone).format(TIME_FORMAT)

    /** 网页"生成@消息"拼出的那段：每个中奖的人 @名字 和他那一层的链接，最后一句恭喜；有中奖的人不知道名字时为 null */
    fun atMessage(postId: Long, entries: List<LotteryEntry>): String? {
        val winners = entries.filter { it.number != null }
        if (winners.any { it.floor.name == null }) return null
        return winners.joinToString("") { entry ->
            val floor = entry.floor.floor
            "@${entry.floor.name} [#$floor](${Posts.floorPath(postId, floor)}) "
        } + LotteryOutcome.Won.text
    }

    /** 网页打乱楼层的办法：随机数用 cyrb128 算出四个种子交给 sfc32，按生成的数排出楼层的新顺序，整数运算照 JavaScript 的 32 位规则 */
    fun shuffledOrder(randomness: String, size: Int): List<Int> {
        val next = sfc32(cyrb128(randomness))
        return List(size) { it to next() }.sortedBy { it.second }.map { it.first }
    }

    private fun cyrb128(text: String): IntArray {
        var h1 = 1779033703
        var h2 = 3144134277L.toInt()
        var h3 = 1013904242
        var h4 = 2773480762L.toInt()
        for (char in text) {
            val k = char.code
            h1 = h2 xor ((h1 xor k) * 597399067)
            h2 = h3 xor ((h2 xor k) * 2869860233L.toInt())
            h3 = h4 xor ((h3 xor k) * 951274213)
            h4 = h1 xor ((h4 xor k) * 2716044179L.toInt())
        }
        h1 = (h3 xor (h1 ushr 18)) * 597399067
        h2 = (h4 xor (h2 ushr 22)) * 2869860233L.toInt()
        h3 = (h1 xor (h3 ushr 17)) * 951274213
        h4 = (h2 xor (h4 ushr 19)) * 2716044179L.toInt()
        return intArrayOf(h1 xor h2 xor h3 xor h4, h2 xor h1, h3 xor h1, h4 xor h1)
    }

    private fun sfc32(seed: IntArray): () -> Double {
        var a = seed[0]
        var b = seed[1]
        var c = seed[2]
        var d = seed[3]
        return {
            var t = a + b
            a = b xor (b ushr 9)
            b = c + (c shl 3)
            c = (c shl 21) or (c ushr 11)
            d += 1
            t += d
            c += t
            (t.toLong() and 0xFFFFFFFFL) / 4294967296.0
        }
    }
}
