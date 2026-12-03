package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.LotteryDraw
import com.coderzoe.seekx.core.LotteryEntry
import com.coderzoe.seekx.core.LotteryOutcome
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.CookieJar
import okhttp3.OkHttpClient
import okhttp3.Request

/** 开奖结果：中奖名单、我中没中，me 是现在登录的 uid（没登录时为 null），名单里标出我自己用 */
class LotteryResult(val entries: List<LotteryEntry>, val outcome: LotteryOutcome, val me: Long?)

/** 抽奖开奖，和网页一样在本机算：向站点要楼层名单，向 drand 要随机数（只带轮次，不带 Cookie），再按网页的算法算出中奖名单 */
class Lotteries internal constructor(private val site: SiteClient, private val sessionStore: SessionStore) {
    private val drand: OkHttpClient by lazy { site.http.newBuilder().cookieJar(CookieJar.NO_COOKIES).build() }

    /** 开奖，没做成时给用户看的说明前面带上"开奖"，站点拒绝时用站点的原话 */
    suspend fun draw(draw: LotteryDraw): LotteryResult = failing("开奖") {
        val floors = site.read(NodeSeek.lotteryFloorsUrl(draw), parse = NodeSeek::parseLotteryFloors)
        val randomness = drand.call(Request.Builder().url(NodeSeek.lotteryRandomnessUrl(draw)).build()) { it.body.string() }
        val entries = withContext(Dispatchers.Default) { NodeSeek.drawLottery(draw, floors, NodeSeek.parseLotteryRandomness(randomness)) }
        val me = sessionStore.user?.uid
        LotteryResult(entries, NodeSeek.lotteryOutcome(entries, me), me)
    }
}
