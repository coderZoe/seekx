package com.coderzoe.seekx.data

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

private const val FILE_NAME = "search-history.json"

/** 搜什么，和网页搜索框的种类一样：帖子（category 是分区的代号，null 是全部分区）或用户 */
@Serializable
sealed interface SearchScope {
    @Serializable
    @SerialName("posts")
    data class Posts(val category: String? = null) : SearchScope

    @Serializable
    @SerialName("users")
    data object Users : SearchScope
}

/** 搜过的一次：搜的词和当时搜的种类 */
@Serializable
data class SearchEntry(val query: String, val scope: SearchScope)

/** 搜索历史，照网页搜索框：每搜一次记一条排到最前，词和种类都一样的只留最新那条，最多 [MAX_SEARCH_HISTORY] 条；按身份存在本机 */
class SearchHistory internal constructor(storage: AccountStorage, sessionStore: SessionStore, scope: CoroutineScope) {
    private val records = IdentityRecords(storage, sessionStore, scope, FILE_NAME, SearchEntry.serializer(), MAX_SEARCH_HISTORY) { it }

    /** 当前身份搜过的，从新到旧 */
    val entries: StateFlow<List<SearchEntry>> = records.records.map { it.all }.stateIn(scope, SharingStarted.Eagerly, emptyList())

    fun add(entry: SearchEntry) = records.put(entry) { entry }

    fun remove(entry: SearchEntry) = records.remove(listOf(entry))

    /** 删掉当前身份的全部搜索历史 */
    fun clear() = records.remove(records.records.value.byKey.keys)

    internal suspend fun storedBytes(): Long = records.storedBytes()

    internal suspend fun clearAll() = records.clearAll()
}
