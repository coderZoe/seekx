package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject

/** 签到的两种：固定 5 个鸡腿；试试手气，鸡腿数随机 */
enum class CheckInKind { Fixed, Random }

/** 今天的免费投喂：用了几次，每天几次 */
data class FreeLikes(val used: Int, val max: Int) {
    /** 还有免费的次数 */
    val left: Boolean get() = max > used
}

/** 今天的进度，和网页的进度页、签到页一致：checkIn 是今天签到得的鸡腿，还没签时为 null；发帖和评论是今天已经得的鸡腿和上限 */
data class TodayProgress(
    val checkIn: Int?,
    val postCoins: Int,
    val maxPostCoins: Int,
    val commentCoins: Int,
    val maxCommentCoins: Int,
    val freeLikes: FreeLikes,
)

/** 签到的结果 */
sealed interface CheckInResult {
    /** 签上了：站点的原话，和签到后的鸡腿数 */
    data class Done(val message: String, val coin: Int?) : CheckInResult

    /** 站点不让签，reason 是站点的原话 */
    data class Refused(val reason: String) : CheckInResult
}

/** 今天签到排行榜的一页，按名次排：myGain 是我今天签到得的鸡腿、myOrder 是我的名次，没签或没登录时为 null */
data class CheckInBoard(
    val myGain: Int?,
    val myOrder: Int?,
    override val items: List<CheckInEntry>,
    override val next: Int?,
) : Page<CheckInEntry, Int>

/** 排行榜上的一个人：签到得了几个鸡腿，站点没给名字时 name 为 null */
data class CheckInEntry(val uid: Long, val name: String?, val gain: Int)

/** 签到，和网页排行榜页（/board）一致：两个按钮、排行榜、页上的字 */
internal object Attendance {
    val PROGRESS_URL = siteApi("/api/progress/today")

    /** 网页投喂鸡腿前查免费次数用的，回复里只有免费投喂那两项 */
    val FREE_LIKE_URL = siteApi("/api/progress/today?scope=freelike")
    private const val CHECK_IN_PATH = "/api/attendance"

    /** 排行榜一页的人数，和站点一样 */
    private const val BOARD_PAGE_SIZE = 50
    const val UNSIGNED = "今日还未签到"
    const val BOARD_TITLE = "今日签到鸡腿排行榜"

    fun boardUrl(page: Int) = siteApi("/api/attendance/board?page=$page")

    /** 签过以后网页排行榜页最上面那句 */
    fun signedText(gain: Int, order: Int) = "今日签到获得鸡腿${gain}个，当前排名第$order"

    /** 网页排行榜页上两个按钮的字 */
    fun kindText(kind: CheckInKind) = when (kind) {
        CheckInKind.Fixed -> "鸡腿 x 5"
        CheckInKind.Random -> "试试手气"
    }

    /** 排行榜的第 page 页 */
    fun board(text: String, page: Int): CheckInBoard {
        val json = parseJsonObject(text) ?: throw UnreadableReply()
        val record = json["record"] as? JsonObject
        val entries = (json["list"] as? JsonArray).orEmpty().mapNotNull { item ->
            val entry = item as? JsonObject ?: return@mapNotNull null
            CheckInEntry(entry.long("member_id") ?: return@mapNotNull null, entry.str("member_name"), entry.int("gain") ?: 0)
        }
        val total = json.int("total") ?: entries.size
        val next = (page + 1).takeIf { entries.isNotEmpty() && page * BOARD_PAGE_SIZE < total }
        return CheckInBoard(record?.int("gain"), json.int("order").takeIf { record != null }, entries, next)
    }

    /** 网页进度页按每帖 5 个鸡腿算发帖得的鸡腿，评论按每条 1 个 */
    private const val COINS_PER_POST = 5

    /** progress 是今日进度，没登录时站点拒绝；board 是签到排行榜第 1 页，里面有自己今天的签到 */
    fun today(progress: String, board: CheckInBoard): TodayProgress {
        val bonus = Responses.accepted(progress)
        return TodayProgress(
            checkIn = board.myGain,
            postCoins = (bonus.int("postBonusCount") ?: 0) * COINS_PER_POST,
            maxPostCoins = (bonus.int("maxPostBonusCount") ?: 0) * COINS_PER_POST,
            commentCoins = bonus.int("commentBonusCount") ?: 0,
            maxCommentCoins = bonus.int("maxCommentBonusCount") ?: 0,
            freeLikes = bonus.freeLikes(),
        )
    }

    /** 投喂鸡腿前查的免费次数 */
    fun freeLikes(text: String): FreeLikes = Responses.accepted(text).freeLikes()

    private fun JsonObject.freeLikes() = FreeLikes(int("freeLikeUsed") ?: 0, int("maxFreeLike") ?: 0)

    fun checkInRequest(kind: CheckInKind) = SiteRequest("$CHECK_IN_PATH?random=${kind == CheckInKind.Random}", body = null)

    fun checkIn(text: String): CheckInResult {
        Responses.refusal(text)?.let { return CheckInResult.Refused(it.message.orEmpty()) }
        val json = Responses.accepted(text)
        return CheckInResult.Done(json.str("message").orEmpty(), json.int("current"))
    }
}
