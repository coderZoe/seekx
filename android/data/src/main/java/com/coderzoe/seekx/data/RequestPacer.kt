package com.coderzoe.seekx.data

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/** 一个排着队的请求，page 表示打开页面；轮到时 [ready] 完成 */
private class Turn(val page: Boolean) {
    val ready = CompletableDeferred<Unit>()
}

/** 一份名额：攒着几个，每秒恢复几个，最多攒几个 */
private class Bucket(var rate: Double, private val burst: Double) {
    var tokens = burst

    fun refill(elapsedMs: Long) {
        tokens = min(burst, tokens + elapsedMs * rate / 1000)
    }

    /** 攒到 needed 个还要等几毫秒，已经够了为 0 */
    fun waitMs(needed: Double): Double = max((needed - tokens) / rate * 1000, 0.0)
}

/**
 * 站点请求的名额，分两份：所有请求共用的一份照站点自己的限速，每秒恢复 [PACE_RATE] 个、最多攒 [PACE_BURST] 个；
 * 打开页面（HTML）另有一份照 Cloudflare 对连续打开页面的限制，每秒恢复 [PAGE_PACE_RATE] 个、最多攒 [PAGE_PACE_BURST] 个。
 * 每个请求发出前领一个，打开页面的两份各领一个；用户在等的可以用光，提前取的和定时查的每份都要留下 [PACE_RESERVE] 个。
 * 不够时按 [SiteWork.Kind] 先后、同一类里按事轮流排队，排着的页面在等页面那份时，不打开页面的照样先发；
 * 被站点拒绝时（[refused]）共用的那份清零、速度减半，之后每 [PACE_RECOVER_MS] 没再被拒加回 [PACE_RECOVER_STEP]；clock 是毫秒数，只用来算间隔
 */
internal class RequestPacer(private val scope: CoroutineScope, private val clock: () -> Long) {
    private val lock = Any()
    private val site = Bucket(PACE_RATE, PACE_BURST.toDouble())
    private val pages = Bucket(PAGE_PACE_RATE, PAGE_PACE_BURST.toDouble())
    private var refilledAt = clock()

    /** 上次被拒或者加速的时候，从这时起满 [PACE_RECOVER_MS] 没再被拒就加速一档 */
    private var calmSince = refilledAt

    /** 排着队的请求：每一类里按事分组，组按轮到的先后排 */
    private val queues = SiteWork.Kind.entries.associateWith { LinkedHashMap<String, ArrayDeque<Turn>>() }
    private var wakeUp: Job? = null

    /** 现在共用的那份每秒恢复几个，被拒后会变小 */
    val currentRate: Double get() = synchronized(lock) { refill(); site.rate }

    /** 替 work 领名额，page 为 true 时是打开页面、两份各领一个；轮到之前一直等着 */
    suspend fun acquire(work: SiteWork, page: Boolean) {
        val turn = Turn(page)
        release(synchronized(lock) {
            queues.getValue(work.kind).getOrPut(work.name, ::ArrayDeque).addLast(turn)
            dispatch()
        })
        try {
            turn.ready.await()
        } catch (e: CancellationException) {
            release(synchronized(lock) {
                leave(work, turn)
                dispatch()
            })
            throw e
        }
    }

    /** 站点嫌太快拒绝了一个请求：共用的那份清零，速度减半 */
    fun refused() {
        release(synchronized(lock) {
            refill()
            site.tokens = 0.0
            site.rate = max(PACE_MIN_RATE, site.rate / 2)
            calmSince = clock()
            dispatch()
        })
    }

    /** 名额够的就放行，返回放行的，在锁外面通知它们；还有排着的就定好最早能放行的时候再来 */
    private fun dispatch(): List<Turn> {
        refill()
        val granted = mutableListOf<Turn>()
        while (true) {
            val turn = takeReady() ?: break
            site.tokens -= 1
            if (turn.page) pages.tokens -= 1
            granted += turn
        }
        scheduleWakeUp()
        return granted
    }

    /**
     * 取出现在就能放行的那一个：按类的先后，同一类里按事轮流，一件事里按排进来的先后，跳过还在等页面那份的。
     * 这件事还有排着的，就排到这一类的最后
     */
    private fun takeReady(): Turn? {
        for (kind in SiteWork.Kind.entries) {
            val groups = queues.getValue(kind)
            for ((name, waiting) in groups) {
                val turn = waiting.firstOrNull { waitMs(it, kind) == 0.0 } ?: continue
                groups.remove(name)
                waiting.remove(turn)
                if (waiting.isNotEmpty()) groups[name] = waiting
                return turn
            }
        }
        return null
    }

    private fun leave(work: SiteWork, turn: Turn) {
        val groups = queues.getValue(work.kind)
        val waiting = groups[work.name] ?: return
        waiting.remove(turn)
        if (waiting.isEmpty()) groups.remove(work.name)
    }

    /** 这一类的这个请求还要等几毫秒名额才够，够了为 0 */
    private fun waitMs(turn: Turn, kind: SiteWork.Kind): Double {
        val needed = needed(kind)
        return max(site.waitMs(needed), if (turn.page) pages.waitMs(needed) else 0.0)
    }

    /** 这一类领名额时每份手边至少要有几个：用户在等的有一个就行，别的要留下 [PACE_RESERVE] 个 */
    private fun needed(kind: SiteWork.Kind): Double = if (kind == SiteWork.Kind.Interactive) 1.0 else 1.0 + PACE_RESERVE

    private fun scheduleWakeUp() {
        wakeUp?.cancel()
        val soonest = SiteWork.Kind.entries.flatMap { kind -> queues.getValue(kind).values.flatMap { waiting -> waiting.map { waitMs(it, kind) } } }.minOrNull() ?: return
        val waitMs = ceil(soonest).toLong().coerceAtLeast(1)
        wakeUp = scope.launch {
            delay(waitMs)
            release(synchronized(lock) { dispatch() })
        }
    }

    /** 按过去的时间恢复两份名额；共用的那份被拒后满 [PACE_RECOVER_MS] 没再被拒的，每满一次加速一档 */
    private fun refill() {
        val now = clock()
        site.refill(now - refilledAt)
        pages.refill(now - refilledAt)
        refilledAt = now
        while (site.rate < PACE_RATE && now - calmSince >= PACE_RECOVER_MS) {
            site.rate = min(PACE_RATE, site.rate + PACE_RECOVER_STEP)
            calmSince += PACE_RECOVER_MS
        }
    }

    private fun release(turns: List<Turn>) = turns.forEach { it.ready.complete(Unit) }
}
