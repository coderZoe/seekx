package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.SiteUser
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val LOGIN_MESSAGE = "登录后才能屏蔽"

/** 屏蔽名单现在的样子 */
sealed interface BlockList {
    /** 这个人有没有被屏蔽；名单还没取到时不知道，为 null */
    fun isBlocked(uid: Long?): Boolean?

    /** 藏不藏这个人的帖子和楼层：名单上有才藏，名单还没取到时不藏 */
    fun hides(uid: Long?): Boolean = isBlocked(uid) == true

    /** 没登录，没有名单，谁都没被屏蔽 */
    data object LoggedOut : BlockList {
        override fun isBlocked(uid: Long?) = false
    }

    /** 正在取 */
    data object Loading : BlockList {
        override fun isBlocked(uid: Long?) = null
    }

    /** 没取到，reason 是给用户看的原因 */
    class Failed internal constructor(val reason: String) : BlockList {
        override fun isBlocked(uid: Long?) = null
    }

    /** 取到了 */
    class Loaded internal constructor(private val byUid: Map<Long, SiteUser>) : BlockList {
        /** 名单上的人，按屏蔽的先后 */
        val members: List<SiteUser> by lazy { byUid.values.toList() }

        override fun isBlocked(uid: Long?) = uid != null && uid in byUid

        internal fun adding(uid: Long, name: String) = if (uid in byUid) this else Loaded(byUid + (uid to SiteUser(uid, name)))

        internal fun removing(uid: Long) = if (uid in byUid) Loaded(byUid - uid) else this
    }
}

/** 我的屏蔽名单，和网页同一份，只放在内存里：每次登录取一次，在 app 里屏蔽或解除成功后直接改，退出登录时清掉；作者在名单里的帖子和楼层不显示 */
class Blocks internal constructor(private val site: SiteClient, private val sessionStore: SessionStore, private val scope: CoroutineScope) {
    private val state = AccountState(sessionStore, scope) { who -> if (who.uid == null) BlockList.LoggedOut else BlockList.Loading }

    val list: StateFlow<BlockList> = state.value

    /** 跟着账号走：换了账号或退出时旧名单作废；打开 app、登录、重新登录时登录着就在后台取一份新的；有地方开始看名单时，上次没取到的话再取一次 */
    init {
        sessionStore.followLogin(scope) { uid -> if (uid != null) withContext(SiteWork.prefetch("屏蔽名单")) { load() } }
        scope.launch {
            var watching = 0
            state.subscribers.collect { count ->
                if (count > watching && list.value is BlockList.Failed) load()
                watching = count
            }
        }
    }

    /** 重新取名单：还没有名单时取不到就记成 [BlockList.Failed]；已经有名单时取的时候照常用旧的，取不到时旧的留着并抛出异常 */
    suspend fun refresh() {
        sessionStore.requireUser(LOGIN_MESSAGE)
        if (list.value !is BlockList.Loaded) return load()
        val owner = sessionStore.identity
        val next = fetch()
        state.update(owner) { next }
    }

    /** 屏蔽一个人，站点按名字屏蔽，成功后把这个人加进名单 */
    suspend fun block(uid: Long, name: String) {
        sessionStore.requireUser(LOGIN_MESSAGE)
        val owner = sessionStore.identity
        NodeSeek.checkAccepted(site.post(NodeSeek.blockRequest(name)))
        state.update(owner) { (it as? BlockList.Loaded)?.adding(uid, name) ?: it }
    }

    /** 解除屏蔽，成功后把这个人从名单里去掉 */
    suspend fun unblock(uid: Long) {
        sessionStore.requireUser(LOGIN_MESSAGE)
        val owner = sessionStore.identity
        NodeSeek.checkAccepted(site.post(NodeSeek.unblockRequest(uid)))
        state.update(owner) { (it as? BlockList.Loaded)?.removing(uid) ?: it }
    }

    private suspend fun load() {
        val owner = sessionStore.identity
        state.update(owner) { BlockList.Loading }
        val next = try {
            fetch()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            BlockList.Failed(e.userMessage())
        }
        state.update(owner) { next }
    }

    private suspend fun fetch(): BlockList.Loaded {
        val members = site.read(NodeSeek.BLOCK_LIST_URL, parse = NodeSeek::parseBlockList)
        return BlockList.Loaded(members.mapNotNull { member -> member.uid?.let { it to member } }.toMap(LinkedHashMap()))
    }
}
