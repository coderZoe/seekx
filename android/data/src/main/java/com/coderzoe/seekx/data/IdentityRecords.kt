package com.coderzoe.seekx.data

import android.util.AtomicFile
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerializationException
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import java.io.FileNotFoundException
import java.io.IOException

/** 一组记录现在的样子：问某一条在不在、一共几条、按顺序列出全部（最近放进来的在前） */
class Records<K, T> internal constructor(internal val byKey: Map<K, T>) {
    operator fun contains(key: K): Boolean = key in byKey

    val size: Int get() = byKey.size

    fun isEmpty(): Boolean = byKey.isEmpty()

    /** 全部记录，最近放进来的在前 */
    val all: List<T> by lazy { byKey.values.toList() }

    companion object {
        /** 一条都没有 */
        fun <K, T> empty(): Records<K, T> = Records(emptyMap())
    }
}

/** 按身份存在本机的一组记录，存在那个身份的数据文件 fileName 里：按键索引，最近放进来的在前，最多 limit 条；每次改动换成一份新的 [Records]，再在后台按顺序写回文件，跟着登录状态换成那个身份的记录 */
internal class IdentityRecords<K, T>(
    private val storage: AccountStorage,
    private val sessionStore: SessionStore,
    private val scope: CoroutineScope,
    private val fileName: String,
    item: KSerializer<T>,
    private val limit: Int,
    private val keyOf: (T) -> K,
) {
    private val serializer = ListSerializer(item)
    private val state = MutableStateFlow(Records.empty<K, T>())
    private val lock = Mutex()
    private var loaded: Identity? = null

    /** 当前身份的记录 */
    val records: StateFlow<Records<K, T>> = state

    /** 跟着身份换成那个身份的记录 */
    init {
        sessionStore.followIdentity(scope) { who -> change(who) { it } }
    }

    /** 放进一条并排到最前面，已经有这个键时 make 拿到原来那条，可以留下原来的一部分 */
    fun put(key: K, make: (old: T?) -> T) = change { records ->
        val next = LinkedHashMap<K, T>(minOf(records.size + 1, limit))
        next[key] = make(records[key])
        for ((k, v) in records) {
            if (next.size >= limit) break
            if (k != key) next[k] = v
        }
        next
    }

    /** 把几条放回去：插到比它旧的第一条前面（newerFirst 是记录本来的先后），已经有这个键的不放；超过上限时去掉最后面的 */
    fun insert(items: List<T>, newerFirst: Comparator<T>) = change { records ->
        val back = items.filter { keyOf(it) !in records }
        if (back.isEmpty()) return@change records
        val entries = records.values.toMutableList()
        back.sortedWith(newerFirst).forEach { item ->
            val at = entries.indexOfFirst { newerFirst.compare(item, it) < 0 }
            entries.add(if (at < 0) entries.size else at, item)
        }
        entries.take(limit).associateByTo(LinkedHashMap(), keyOf)
    }

    fun remove(keys: Collection<K>) = change { records ->
        if (keys.none { it in records }) records else LinkedHashMap(records).apply { keys.forEach { remove(it) } }
    }

    /** 所有身份存的这组记录一共占多少字节 */
    suspend fun storedBytes(): Long = withContext(Dispatchers.IO) { storage.dataFilesNamed(fileName).sumOf { it.length() } }

    /** 删掉所有身份存的这组记录，当前身份的跟着变空 */
    suspend fun clearAll() = lock.withLock {
        withContext(Dispatchers.IO) { storage.dataFilesNamed(fileName).forEach { AtomicFile(it).delete() } }
        state.value = Records.empty()
    }

    /** 当前身份的记录，还没从文件里读出来时先读 */
    suspend fun current(): Records<K, T> {
        val who = sessionStore.identity
        return lock.withLock {
            load(who)
            state.value
        }
    }

    /** 改当前身份的记录 */
    private fun change(edit: (Map<K, T>) -> Map<K, T>) = change(sessionStore.identity, edit)

    private fun change(who: Identity, edit: (Map<K, T>) -> Map<K, T>) {
        scope.launch {
            lock.withLock {
                load(who)
                val current = state.value.byKey
                val next = edit(current)
                if (next === current) return@withLock
                state.value = Records(next)
                write(who, next.values.toList())
            }
        }
    }

    /** 换成这个身份的记录，已经是它的就不再读 */
    private suspend fun load(who: Identity) {
        if (loaded == who) return
        state.value = Records(read(who))
        loaded = who
    }

    private suspend fun read(who: Identity): Map<K, T> = withContext(Dispatchers.IO) {
        val saved = try {
            Json.decodeFromString(serializer, String(file(who).readFully(), Charsets.UTF_8))
        } catch (_: FileNotFoundException) {
            emptyList()
        } catch (e: IOException) {
            Diagnostics.failed("读写本机的记录", e)
            emptyList()
        } catch (e: SerializationException) {
            Diagnostics.failed("读写本机的记录", e)
            emptyList()
        }
        saved.asSequence().take(limit).associateByTo(LinkedHashMap(), keyOf)
    }

    private suspend fun write(who: Identity, records: List<T>) = withContext(Dispatchers.IO) {
        val file = file(who)
        val stream = file.startWrite()
        try {
            stream.write(Json.encodeToString(serializer, records).toByteArray())
            file.finishWrite(stream)
        } catch (e: IOException) {
            Diagnostics.failed("读写本机的记录", e)
            file.failWrite(stream)
        }
    }

    private fun file(who: Identity) = AtomicFile(storage.dataFile(who.uid, fileName))
}
