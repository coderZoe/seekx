package com.coderzoe.seekx.data

import android.util.AtomicFile
import com.coderzoe.seekx.core.CommentNotice
import com.coderzoe.seekx.core.CommentRelation
import com.coderzoe.seekx.core.FloorRef
import com.coderzoe.seekx.core.FloorSnippet
import com.coderzoe.seekx.core.Inline
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.PostPage
import com.coderzoe.seekx.core.ReplyKind
import com.coderzoe.seekx.core.SiteRefusal
import com.coderzoe.seekx.core.SnippetTarget
import com.coderzoe.seekx.core.UnreadableReply
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import java.io.FileNotFoundException
import java.io.IOException
import java.time.Instant

private const val FILE_NAME = "floor-snippets.json"


/** 通知里一层楼的内容现在的样子 */
sealed interface FloorContent {
    /** 取到的内容，别的时候为 null */
    val snippet: FloorSnippet? get() = null

    /** 还没取到：正在取，或者排着队 */
    data object Loading : FloorContent

    /** 这层已经看不到了 */
    data object Gone : FloorContent

    /** 取的时候出错了，下次用到时再取 */
    data object Failed : FloorContent

    data class Ready(override val snippet: FloorSnippet) : FloorContent
}

/** 通知里的楼层内容现在的样子，按楼层查。myName 是现在登录的账号的名字，没登录时为 null */
class FloorContents internal constructor(
    private val saved: Map<FloorRef, FloorSnippet?>,
    private val failed: Set<FloorRef>,
    private val myName: String?,
) {
    operator fun get(floor: FloorRef): FloorContent = when {
        floor in saved -> saved[floor]?.let(FloorContent::Ready) ?: FloorContent.Gone
        floor in failed -> FloorContent.Failed
        else -> FloorContent.Loading
    }

    /** 这条评论和我的关系，评论内容还没取到时只能从所在列表判断 */
    fun relation(notice: CommentNotice): CommentRelation = NodeSeek.relation(notice, this[notice.floor].snippet, myName)

    /** 这条评论回复或引用了我时，我在那一层的原话；没有要显示的原话时为 null */
    fun original(notice: CommentNotice): FloorContent? =
        NodeSeek.originalFloor(this[notice.floor].snippet, myName)?.let { get(FloorRef(notice.floor.postId, it)) }
}

/** 通知要显示的一层楼，time 是这条通知的时间 */
internal data class WantedFloor(val floor: FloorRef, val time: Instant?)

/** 一个账号的楼层内容存在哪个文件，以及读完了没有。没登录时没有文件 */
private class Account(val file: AtomicFile?, val restored: Deferred<Unit>)

/** 通知里显示的楼层内容：按楼层所在的页合并，一页页顺序取，同一页只取一次；按账号存在本机，超过上限时删掉通知时间最旧的 */
internal class FloorSnippets(
    private val storage: AccountStorage,
    private val sessionStore: SessionStore,
    private val scope: CoroutineScope,
    private val loadPage: suspend (postId: Long, page: Int) -> PostPage,
) {
    private var saved = emptyMap<FloorRef, FloorSnippet?>()
    private var failed = emptySet<FloorRef>()
    private val state = MutableStateFlow(FloorContents(saved, failed, myName))
    private val noticeTimes = mutableMapOf<FloorRef, Long>()
    private val queue = linkedMapOf<FloorRef, Long>()
    private var worker: Job? = null
    private var account = Account(null, CompletableDeferred(Unit))

    val contents: StateFlow<FloorContents> = state

    private val myName: String? get() = sessionStore.user?.name

    /** 在后台取这些楼层里还没有内容的，见 [fetch] */
    fun request(wanted: List<WantedFloor>) {
        scope.launch { fetch(wanted) }
    }

    /** 取这些楼层里还没有内容的，回复或引用了我的楼层，我的原话也一起取；排着的都取完（或者取不到）才返回。要在主线程调用 */
    suspend fun fetch(wanted: List<WantedFloor>) {
        val asked = account
        asked.restored.await()
        if (asked !== account) return
        wanted.forEach { want(it.floor, it.time?.toEpochMilli() ?: 0) }
        publish()
        if (queue.isNotEmpty() && worker?.isActive != true) worker = scope.launch(SiteWork.prefetch("通知里的楼层")) { drain(asked) }
        worker?.join()
    }

    /** 换成 uid 这个账号的楼层内容：停下上一个账号还在读的和还在取的，读出这个账号存的。uid 为 null 时没登录，什么都没有 */
    fun switchTo(uid: Long?) {
        account.restored.cancel()
        worker?.cancel()
        queue.clear()
        noticeTimes.clear()
        saved = emptyMap()
        failed = emptySet()
        publish()
        val file = uid?.let { AtomicFile(storage.cacheFile(it, FILE_NAME)) }
        account = Account(file, scope.async { if (file != null) restore(file) })
    }

    /** 所有账号存的楼层内容占多少字节 */
    suspend fun storedBytes(): Long = withContext(Dispatchers.IO) { storage.cacheFilesNamed(FILE_NAME).sumOf { it.length() } }

    /** 删掉所有账号存的楼层内容：先停下正在取的，删完当前账号从空的开始 */
    suspend fun clearAll() {
        val current = sessionStore.identity.uid
        switchTo(null)
        withContext(Dispatchers.IO) { storage.cacheFilesNamed(FILE_NAME).forEach { AtomicFile(it).delete() } }
        switchTo(current)
    }

    private fun want(floor: FloorRef, time: Long) {
        if (floor in saved) {
            noticeTimes[floor] = maxOf(noticeTimes[floor] ?: 0, time)
            wantOriginals(floor, saved[floor], time)
        } else {
            failed = failed - floor
            queue[floor] = maxOf(queue[floor] ?: 0, time)
        }
    }

    /** 这层回复或引用了我时，我的原话也要显示 */
    private fun wantOriginals(floor: FloorRef, snippet: FloorSnippet?, time: Long) {
        NodeSeek.originalFloor(snippet, myName)?.let { want(FloorRef(floor.postId, it), time) }
    }

    /** 一页页取，取到没有排着的为止。站点不给看、读不懂的那一页记成没取到，别的照常取；网络或站点出了问题时排着的都记成没取到 */
    private suspend fun drain(owner: Account) {
        val file = owner.file ?: return
        var loaded: PostPage? = null
        while (true) {
            val first = queue.keys.firstOrNull() ?: break
            val number = NodeSeek.pageOfFloor(first.floor)
            val page = try {
                loaded?.takeIf { it.id == first.postId && it.page == number } ?: loadPage(first.postId, number)
            } catch (e: CancellationException) {
                throw e
            } catch (_: PageGone) {
                null
            } catch (e: Exception) {
                Diagnostics.failed("取通知里的楼层", e)
                val onlyThisPage = e is SiteRefusal || e is UnreadableReply
                fail(if (onlyThisPage) onPage(first.postId, number) else queue.keys.toList())
                continue
            }
            loaded = page
            take(first.postId, number, page)
            save(file)
        }
    }

    /** 收下这一页上排队的楼层，page 为 null 表示这一页已经没有了 */
    private fun take(postId: Long, number: Int, page: PostPage?) {
        val floors = onPage(postId, number)
        val comments = page?.comments.orEmpty().associateBy { it.floor }
        val snippets = floors.associateWith { floor -> page?.let { comments[floor.floor]?.let { comment -> NodeSeek.snippet(comment, it.title) } } }
        val times = floors.associateWith { queue.remove(it) ?: 0 }
        noticeTimes += times
        saved = withinLimit(saved + snippets)
        snippets.forEach { (floor, snippet) -> wantOriginals(floor, snippet, times.getValue(floor)) }
        publish()
    }

    /** 这些楼层不再排着，记成没取到 */
    private fun fail(floors: List<FloorRef>) {
        floors.forEach(queue::remove)
        failed = failed + floors
        publish()
    }

    private fun onPage(postId: Long, number: Int) = queue.keys.filter { it.postId == postId && NodeSeek.pageOfFloor(it.floor) == number }

    /** 超过上限时去掉通知时间最旧的几层，一次只多出几层，逐个挑出最旧的 */
    private fun withinLimit(floors: Map<FloorRef, FloorSnippet?>): Map<FloorRef, FloorSnippet?> {
        if (floors.size <= MAX_SNIPPET_FLOORS) return floors
        val kept = LinkedHashMap(floors)
        while (kept.size > MAX_SNIPPET_FLOORS) {
            val oldest = kept.keys.minBy { noticeTimes[it] ?: 0 }
            kept.remove(oldest)
            noticeTimes.remove(oldest)
        }
        return kept
    }

    private fun publish() {
        state.value = FloorContents(saved, failed, myName)
    }

    /** 读出存下的楼层内容，读不出的那一层当作没有存 */
    private suspend fun restore(file: AtomicFile) {
        val floors = withContext(Dispatchers.IO) {
            try {
                LocalJson.decodeFromString(SavedFloorList, String(file.readFully(), Charsets.UTF_8))
            } catch (_: FileNotFoundException) {
                emptyList()
            } catch (e: IOException) {
                Diagnostics.failed("读写本机存的楼层内容", e)
                emptyList()
            } catch (e: SerializationException) {
                Diagnostics.failed("读写本机存的楼层内容", e)
                emptyList()
            }
        }
        floors.forEach { noticeTimes[it.ref] = it.noticeTime }
        saved = floors.associate { it.ref to it.snippet?.toSnippet() }
        publish()
    }

    private suspend fun save(file: AtomicFile) {
        val floors = saved.map { (floor, snippet) -> SavedFloor(floor.postId, floor.floor, snippet?.let(::SavedSnippet), noticeTimes[floor] ?: 0) }
        withContext(Dispatchers.IO) {
            val stream = file.startWrite()
            try {
                stream.write(LocalJson.encodeToString(SavedFloorList, floors).toByteArray())
                file.finishWrite(stream)
            } catch (e: IOException) {
                Diagnostics.failed("读写本机存的楼层内容", e)
                file.failWrite(stream)
            }
        }
    }
}

/** 存在本机的楼层，一层一层读 */
private object SavedFloorList : LenientList<SavedFloor>(SavedFloor.serializer())

/** 存在本机的一层楼。snippet 为 null 表示这层已经看不到了，noticeTime 是用到它的最新一条通知的时间 */
@Serializable
private class SavedFloor(val postId: Long, val floor: Int, val snippet: SavedSnippet?, val noticeTime: Long) {
    val ref: FloorRef get() = FloorRef(postId, floor)
}

/** 存在本机的楼层内容，和 [FloorSnippet] 一一对应。通知里的楼层只有文字和表情 */
@Serializable
internal class SavedSnippet(val title: String, val words: List<SavedWord>, val targets: List<SavedTarget>) {
    constructor(snippet: FloorSnippet) : this(
        snippet.title,
        snippet.inlines.mapNotNull(SavedWord::of),
        snippet.targets.map { SavedTarget(it.floor, it.name, SavedReplyKind.of(it.kind)) },
    )

    fun toSnippet() = FloorSnippet(title, words.map(SavedWord::toInline), targets.map { SnippetTarget(it.floor, it.name, it.kind.kind) })
}

@Serializable
internal sealed interface SavedWord {
    fun toInline(): Inline

    @Serializable
    @SerialName("text")
    class Text(val text: String, val bold: Boolean, val italic: Boolean, val strike: Boolean) : SavedWord {
        override fun toInline() = Inline.Text(text, bold, italic, strike)
    }

    @Serializable
    @SerialName("sticker")
    class Sticker(val url: String, val code: String?, val still: String?) : SavedWord {
        override fun toInline() = Inline.Sticker(url, code, still)
    }

    companion object {
        fun of(inline: Inline): SavedWord? = when (inline) {
            is Inline.Text -> Text(inline.text, inline.bold, inline.italic, inline.strike)
            is Inline.Sticker -> Sticker(inline.url, inline.code, inline.still)
            is Inline.Link, is Inline.Mention, is Inline.FloorLink, is Inline.ReplyMark, is Inline.Reply, Inline.LineBreak -> null
        }
    }
}

@Serializable
internal class SavedTarget(val floor: Int, val name: String, val kind: SavedReplyKind)

/** 存在本机的回复种类，存的值写死，不跟着 [ReplyKind] 的名字变 */
@Serializable
internal enum class SavedReplyKind(val kind: ReplyKind) {
    @SerialName("reply") Reply(ReplyKind.Reply),
    @SerialName("quote") Quote(ReplyKind.Quote);

    companion object {
        fun of(kind: ReplyKind): SavedReplyKind = when (kind) {
            ReplyKind.Reply -> Reply
            ReplyKind.Quote -> Quote
        }
    }
}
