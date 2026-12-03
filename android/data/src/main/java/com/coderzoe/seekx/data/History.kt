package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.ReadLimit
import com.coderzoe.seekx.core.SiteUser
import java.time.Instant
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

private const val FILE_NAME = "history.json"


/** 浏览历史里的一个帖子，都是看的时候记下的：标题、分区、阅读权限、楼主（不知道时没有）、几时看的。浏览数、回复数这些会变的不记 */
@Serializable
class Visit internal constructor(
    val postId: Long,
    val title: String,
    val category: String?,
    @SerialName("rank") private val readRank: Int,
    val opUid: Long?,
    val opName: String?,
    @SerialName("viewedAt") private val viewedAtMillis: Long,
) {
    val readLimit: ReadLimit? get() = ReadLimit.of(readRank)

    val time: Instant get() = Instant.ofEpochMilli(viewedAtMillis)

    /** 标题或楼主的名字里有没有 text，不分大小写 */
    fun matches(text: String): Boolean = title.contains(text, ignoreCase = true) || opName?.contains(text, ignoreCase = true) == true
}

/** 浏览历史，按身份存在本机：点开帖子、内容取到时记一条，同一个帖子再看时换上新的标题和时间并排到最前 */
class History internal constructor(storage: AccountStorage, sessionStore: SessionStore, settings: Settings, scope: CoroutineScope) {
    private val records = IdentityRecords(storage, sessionStore, scope, FILE_NAME, Visit.serializer(), MAX_VISITS, Visit::postId)

    /** 当前身份看过的帖子，从新到旧 */
    val visits: StateFlow<Records<Long, Visit>> = records.records

    /** 帖子列表里要标成看过的帖子：设置里打开了"标出看过的帖子"时是看过的帖子，关掉时没有 */
    val marked: StateFlow<Records<Long, Visit>> =
        combine(records.records, settings.markVisited) { visits, mark -> if (mark) visits else Records.empty() }
            .stateIn(scope, SharingStarted.Eagerly, Records.empty())

    /** 看了一个帖子：op 是楼主，不知道时为 null */
    fun record(postId: Long, title: String, category: String?, readLimit: ReadLimit?, op: SiteUser?) = records.put(postId) {
        Visit(postId, title, category, ReadLimit.rankOf(readLimit), op?.uid, op?.name, System.currentTimeMillis())
    }

    /** 删掉这些帖子的记录，返回删掉的那几条和它们在 [visits] 里原来的位置，撤销时交给 [restore] */
    fun remove(postIds: Set<Long>): List<IndexedValue<Visit>> {
        val removed = visits.value.all.withIndex().filter { it.value.postId in postIds }
        records.remove(postIds)
        return removed
    }

    /** 把删掉的几条放回原来的位置：index 是删之前在 [visits] 里的位置（从 0 数） */
    fun restore(visits: List<IndexedValue<Visit>>) = records.insert(visits)

    /** 所有身份的浏览历史在本机占多少字节 */
    internal suspend fun storedBytes(): Long = records.storedBytes()

    /** 删掉所有身份的浏览历史 */
    internal suspend fun clearAll() = records.clearAll()
}
