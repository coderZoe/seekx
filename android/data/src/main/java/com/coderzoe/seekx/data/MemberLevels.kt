package com.coderzoe.seekx.data

import android.os.SystemClock
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Job
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/** 一处界面要显示等级的人，各自按从上到下排：onScreen 在屏幕上，用户正看着；ahead 在下面快要看到，不和 onScreen 重复 */
data class LevelRange(val onScreen: List<Long>, val ahead: List<Long>)

/** 楼层作者的等级，照 NodeSeek X 的等级标签：按 uid 一个个查用户信息，记在内存里，最多 [MAX_LEVELS_KEPT] 个人，查到超过 [LEVEL_FRESH_MS] 的再看到时先给旧的、在后台重查；屏幕上的算用户在等的请求，快要看到的算提前取的；只在主线程上用 */
class MemberLevels internal constructor(private val site: SiteClient, private val scope: CoroutineScope) {
    private val state = MutableStateFlow<Map<Long, Int>>(emptyMap())

    /** 查到的等级，uid 对应等级，查到或者变了时更新 */
    val known: StateFlow<Map<Long, Int>> = state.asStateFlow()

    /** 每个人的等级是什么时候查到的。按最近看到的先后排，最久没看到的在最前面，满了先丢它 */
    private val checkedAt = object : LinkedHashMap<Long, Long>(MAX_LEVELS_KEPT, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Long, Long>): Boolean {
            val full = size > MAX_LEVELS_KEPT
            if (full) state.update { it - eldest.key }
            return full
        }
    }

    /** 现在有几处要这个人的等级：界面上显示的范围，或者等着楼主等级的风险提醒 */
    private val wanted = mutableMapOf<Long, Int>()

    /** 正在查的人。job 是这次的请求，按 work 那一类排队；改成更急的一类时换一个请求，answer 不变，等着的照样拿到结果 */
    private class Lookup(val work: SiteWork, val job: Job, val answer: CompletableDeferred<Int?>)

    private val asking = mutableMapOf<Long, Lookup>()
    private val onScreen = SiteWork.interactive("等级")
    private val ahead = SiteWork.prefetch("等级")

    /** 一处界面要显示这些人的等级，范围变了就发来新的一组：没查过或查到太久的去查，不在新一组里的不要了，到了屏幕上的改按用户在等的排；一直挂着，界面不在了时取消 */
    suspend fun show(ranges: Flow<LevelRange>): Nothing {
        var shown = emptySet<Long>()
        try {
            ranges.collect { range ->
                val next = (range.onScreen + range.ahead).toSet()
                val entering = next - shown
                entering.forEach(::want)
                (shown - next).forEach(::release)
                shown = next
                range.onScreen.filter { (it in entering && stale(it)) || it in asking }.forEach { ask(it, onScreen) }
                range.ahead.filter { it in entering && stale(it) }.forEach { ask(it, ahead) }
            }
            awaitCancellation()
        } finally {
            shown.forEach(::release)
        }
    }

    /** 不管记着的有没有过期，现在就查一次，算调用方那一类请求，界面上正在查这个人时等那一份；查不到时为 null */
    suspend fun fresh(uid: Long): Int? {
        want(uid)
        try {
            return ask(uid, SiteWork.current()).await()
        } finally {
            release(uid)
        }
    }

    /** 别处取到了这个人现在的等级 */
    internal fun record(uid: Long, level: Int) {
        checkedAt[uid] = SystemClock.elapsedRealtime()
        if (state.value[uid] != level) state.update { it + (uid to level) }
    }

    private fun want(uid: Long) {
        wanted[uid] = (wanted[uid] ?: 0) + 1
    }

    /** 少一处要这个人的等级，没人要了就撤回还没查完的 */
    private fun release(uid: Long) {
        val left = wanted.getValue(uid) - 1
        if (left > 0) {
            wanted[uid] = left
        } else {
            wanted.remove(uid)
            asking.remove(uid)?.let {
                it.job.cancel()
                it.answer.cancel()
            }
        }
    }

    /** 没查过，或者查到太久了 */
    private fun stale(uid: Long): Boolean {
        val at = checkedAt[uid] ?: return true
        return SystemClock.elapsedRealtime() - at >= LEVEL_FRESH_MS
    }

    /** 按 work 那一类查这个人的等级：正在查的就用那一份，那一份排在不如 work 急的类里时撤回、重新按 work 排 */
    private fun ask(uid: Long, work: SiteWork): Deferred<Int?> {
        val current = asking[uid]
        if (current != null && current.work.kind <= work.kind) return current.answer
        current?.job?.cancel()
        val answer = current?.answer ?: CompletableDeferred()
        val job = scope.launch(work, CoroutineStart.LAZY) { answer.complete(lookUp(uid)) }
        asking[uid] = Lookup(work, job, answer)
        job.invokeOnCompletion { if (asking[uid]?.job === job) asking.remove(uid) }
        job.start()
        return answer
    }

    private suspend fun lookUp(uid: Long): Int? = try {
        site.read(NodeSeek.memberLevelUrl(uid), parse = NodeSeek::parseMemberLevel).also { record(uid, it) }
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        Diagnostics.failed("查等级", e)
        null
    }
}
