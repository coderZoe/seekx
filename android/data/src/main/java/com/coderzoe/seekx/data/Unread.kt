package com.coderzoe.seekx.data

import android.os.SystemClock
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.SiteRequest
import com.coderzoe.seekx.core.UnreadCounts
import java.util.concurrent.CopyOnWriteArrayList
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** 没看过的私信（含系统通知）、回复和 @我，分项记，只放在内存里：站点页面都带着这几个数，app 显示期间离上次知道满 [UNREAD_CHECK_MS] 才单独查；哪一项和记着的不一样就让跟着它的地方重取，app 标的已读站点收下后在这里减掉 */
class Unread internal constructor(private val site: SiteClient, private val sessionStore: SessionStore, private val scope: CoroutineScope) {
    private val state = AccountState(sessionStore, scope) { UnreadCounts() }

    /** 私信那一项、回复和 @我那两项变了以后要做的事 */
    private val messageFollowers = Followers(scope)
    private val commentFollowers = Followers(scope)

    /** 上次知道未读数的时候：单独查过，或者读到了带着它的站点页面；从启动时算起 */
    @Volatile private var learnedAt = SystemClock.elapsedRealtime()

    /** 当前账号记着的未读数 */
    internal val counts: StateFlow<UnreadCounts> = state.value

    /** app 显示期间运行：离上次知道未读数满 [UNREAD_CHECK_MS] 就查一次 */
    suspend fun watch() = withContext(SiteWork.poll("未读数")) {
        while (true) {
            val wait = learnedAt + UNREAD_CHECK_MS - SystemClock.elapsedRealtime()
            if (wait > 0) delay(wait) else check()
        }
    }

    /** 向站点查一次，等跟着变了的那几项重取的列表都取完；没登录、登录已失效或者查不到时返回 false */
    internal suspend fun sync(): Boolean {
        if (!check()) return false
        messageFollowers.settled()
        commentFollowers.settled()
        return true
    }

    /** 站点页面带的 owner 这个身份的未读数 */
    internal fun update(owner: Identity, counts: UnreadCounts) {
        learnedAt = SystemClock.elapsedRealtime()
        take(owner, counts)
    }

    /** 私信那一项（包括系统通知）变了就做 action，几件事按登记的先后做 */
    internal fun followMessages(action: suspend () -> Unit) = messageFollowers.add(action)

    /** 回复或 @我变了就做 action，几件事按登记的先后做 */
    internal fun followComments(action: suspend () -> Unit) = commentFollowers.add(action)

    /** 告诉站点看过了：在后台发 requests，站点都收下了、账号也没换，才调 accepted 改本机的列表，再在记着的数里减掉它返回的；没收下时什么都不变 */
    internal fun reportViewed(vararg requests: SiteRequest, accepted: () -> UnreadCounts) {
        val owner = sessionStore.identity
        scope.launch(SiteWork.prefetch("告诉站点已读")) {
            try {
                requests.forEach { NodeSeek.checkAccepted(site.post(it)) }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Diagnostics.failed("告诉站点已读", e)
                return@launch
            }
            if (sessionStore.identity != owner) return@launch
            val seen = accepted()
            state.update(owner) { it.without(seen) }
        }
    }

    /** 站点说的 owner 的未读数：哪一项和记着的不一样，就让跟着那一项的地方去做 */
    private fun take(owner: Identity, reported: UnreadCounts) {
        var known: UnreadCounts? = null
        state.update(owner) { current ->
            known = current
            reported
        }
        val before = known ?: return
        if (reported.message != before.message) messageFollowers.changed()
        if (reported.reply != before.reply || reported.atMe != before.atMe) commentFollowers.changed()
    }

    /** 向站点查一次，没登录或登录已失效时不查；查到时返回 true，查不到时等下次 */
    private suspend fun check(): Boolean {
        learnedAt = SystemClock.elapsedRealtime()
        if (sessionStore.user == null) return false
        val owner = sessionStore.identity
        return try {
            take(owner, site.read(NodeSeek.UNREAD_URL, parse = NodeSeek::parseUnread))
            true
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Diagnostics.failed("查未读数", e)
            false
        }
    }
}

/** 一样东西变了以后要做的几件事：按登记的先后一件件做，正在做时又变了，做完再从头做一遍；能等到已经发生的变化都做完。每件事自己处理出错，不往外抛 */
private class Followers(scope: CoroutineScope) {
    private val actions = CopyOnWriteArrayList<suspend () -> Unit>()

    /** 变了几次，和做完时已经变到第几次 */
    private val changes = MutableStateFlow(0)
    private val done = MutableStateFlow(0)

    init {
        scope.launch {
            changes.collect { change ->
                if (change > done.value) {
                    actions.forEach { it() }
                    done.value = change
                }
            }
        }
    }

    fun add(action: suspend () -> Unit) {
        actions += action
    }

    fun changed() = changes.update { it + 1 }

    /** 等到现在为止的变化都做完 */
    suspend fun settled() {
        val upTo = changes.value
        done.first { it >= upTo }
    }
}
