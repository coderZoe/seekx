package com.coderzoe.seekx.data

import android.content.Context
import com.coderzoe.seekx.core.CurrentUser
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json

/** 本机记账号的那一块，和里面的键 */
private const val FILE = "session"
private const val ACCOUNTS_KEY = "accounts"

/** 一个身份：当前账号的 uid，没登录时 uid 为 null，没登录也算一个身份。属于账号的本机数据按身份分开 */
internal data class Identity(val uid: Long?)

/** 手机上记着的一个账号：站点上的资料、登录是不是已失效，和它那套网页数据的名字（WebView 不能分开多套时为 null） */
@Serializable
internal data class AccountRecord(val uid: Long, val name: String?, val level: Int, val admin: Boolean, val expired: Boolean, val webData: String?) {
    val user: CurrentUser get() = CurrentUser(uid, name, level, admin)

    /** 换上站点给的新资料 */
    fun with(user: CurrentUser) = copy(name = user.name, level = user.level, admin = user.admin)
}

/** 手机上记着的账号（按加进来的先后）和当前是哪一个，没登录时 current 为 null */
@Serializable
private data class Accounts(val list: List<AccountRecord> = emptyList(), val current: Long? = null) {
    val currentAccount: AccountRecord? get() = current?.let(::find)

    fun find(uid: Long): AccountRecord? = list.find { it.uid == uid }

    fun replacing(account: AccountRecord) = copy(list = list.map { if (it.uid == account.uid) account else it })
}

/**
 * 登录状态：手机上记着的账号和当前是哪一个，由 app 自己记在本机，登录成功时加进来或换上新的登录、退出时去掉，打开 app 时读出来；
 * 站点页面说的登录用户只用来更新当前账号的资料，对不上时当前账号的登录已失效
 */
internal class SessionStore(context: Context) {
    private val saved = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)
    private val lock = Any()
    private var stored = read()
    private val state = MutableStateFlow(stored.session())
    private val listState = MutableStateFlow(stored.shown())
    private val changes = MutableSharedFlow<Unit>(extraBufferCapacity = 1)
    private val expiring = MutableSharedFlow<Unit>(extraBufferCapacity = 1)

    /** 登录、退出、换账号了几次：请求发出前记下，回来时还是这个数，才说明这期间用的 Cookie 没换过 */
    @Volatile var logins = 0
        private set

    val session: StateFlow<SessionState> = state

    /** 手机上记着的账号，按加进来的先后 */
    val accounts: StateFlow<List<SavedAccount>> = listState

    /** 登录、退出、换账号时发出 */
    val loginChanged: SharedFlow<Unit> = changes

    /** 登录着的账号刚失效时发出 */
    val expired: SharedFlow<Unit> = expiring

    /** 登录着的账号，没登录或登录已失效时为 null */
    val user: CurrentUser? get() = state.value.user

    /** 现在的身份 */
    val identity: Identity get() = state.value.identity()

    /** 当前账号那套网页数据的名字，没登录或用默认那套时为 null */
    val webData: String? get() = synchronized(lock) { stored.currentAccount?.webData }

    /** 手机上记着的这个账号，没有时为 null */
    fun account(uid: Long): AccountRecord? = synchronized(lock) { stored.find(uid) }

    /** 登录着的账号；没登录或登录已失效时抛出 [LoginRequiredException]，没登录时 message 是给用户看的原因 */
    fun requireUser(message: String): CurrentUser = when (val now = state.value) {
        is SessionState.LoggedIn -> now.user
        is SessionState.Expired -> throw LoginRequiredException(SessionState.Expired.MESSAGE)
        SessionState.LoggedOut -> throw LoginRequiredException(message)
    }

    /** 跟着身份走：现在的身份、换了账号或退出时在 scope 里调 onChange，上一次没做完的停掉 */
    fun followIdentity(scope: CoroutineScope, onChange: suspend (Identity) -> Unit) {
        scope.launch { state.map { it.identity() }.distinctUntilChanged().collectLatest(onChange) }
    }

    /** 跟着登录着的账号走：现在的、登录、退出、换账号、登录失效和重新登录时在 scope 里调 onChange（参数是登录着的账号的 uid，没有时为 null），上一次没做完的停掉 */
    fun followLogin(scope: CoroutineScope, onChange: suspend (uid: Long?) -> Unit) {
        scope.launch { state.map { it.user?.uid }.distinctUntilChanged().collectLatest(onChange) }
    }

    /** 登录成功：user 用 webData 这套网页数据登录着，没记着时加到最后，记着时换上这次的登录，再换成当前账号；返回它原来那套网页数据，没有或没换时为 null */
    fun signIn(user: CurrentUser, webData: String?): String? = synchronized(lock) {
        logins++
        val old = stored.find(user.uid)
        val account = AccountRecord(user.uid, user.name, user.level, user.admin, expired = false, webData)
        set(Accounts(if (old == null) stored.list + account else stored.replacing(account).list, user.uid))
        old?.webData?.takeIf { it != webData }
    }

    /** 换成记着的 uid 这个账号，null 是没登录 */
    fun select(uid: Long?) = synchronized(lock) {
        logins++
        set(stored.copy(current = uid?.takeIf { stored.find(it) != null }))
    }

    /** 不再记着 uid 这个账号；它是当前账号时，selectNext 为 true 换成剩下的第一个，否则变成没登录。返回去掉的那个，没记着时为 null */
    fun remove(uid: Long, selectNext: Boolean): AccountRecord? {
        synchronized(lock) {
            val removed = stored.find(uid) ?: return null
            val left = stored.list - removed
            val wasCurrent = stored.current == uid
            if (wasCurrent) logins++
            set(Accounts(left, if (!wasCurrent) stored.current else left.firstOrNull()?.uid?.takeIf { selectNext }))
            return removed
        }
    }

    /**
     * 站点页面说的登录用户（null 是没登录），sentAt 是请求发出前的 [logins]，这期间登录、退出、换过账号时不算数。
     * 说的是当前账号时更新它的资料（标成失效的也恢复），返回 true；当前有账号、页面却说没登录或是别人时，这个账号的登录已失效；没有当前账号时不管页面说的是谁
     */
    fun siteSays(user: CurrentUser?, sentAt: Int): Boolean {
        synchronized(lock) {
            val account = stored.currentAccount
            if (sentAt != logins || account == null) return false
            if (user == null || user.uid != account.uid) {
                if (!account.expired) expiring.tryEmit(Unit)
                set(stored.replacing(account.copy(expired = true)))
                return false
            }
            set(stored.replacing(account.with(user).copy(expired = false)))
            return true
        }
    }

    /** 记着的 uid 这个账号的新资料：change 从现在的资料改出新的，没记着时不管 */
    fun refresh(uid: Long, change: (CurrentUser) -> CurrentUser) = synchronized(lock) {
        stored.find(uid)?.let { set(stored.replacing(it.with(change(it.user)))) }
    }

    fun notifyLoginChanged() {
        changes.tryEmit(Unit)
    }

    private fun set(next: Accounts) {
        if (next == stored) return
        stored = next
        state.value = next.session()
        listState.value = next.shown()
        saved.edit().clear().putString(ACCOUNTS_KEY, Json.encodeToString(Accounts.serializer(), next)).apply()
    }

    private fun read(): Accounts {
        val text = saved.getString(ACCOUNTS_KEY, null) ?: return Accounts()
        return try {
            Json.decodeFromString(Accounts.serializer(), text)
        } catch (e: SerializationException) {
            Diagnostics.failed("读记着的账号", e)
            Accounts()
        }
    }
}

private fun Accounts.session(): SessionState {
    val account = currentAccount ?: return SessionState.LoggedOut
    return if (account.expired) SessionState.Expired(account.user) else SessionState.LoggedIn(account.user)
}

private fun Accounts.shown(): List<SavedAccount> = list.map { SavedAccount(it.user, it.expired) }

private fun SessionState.identity() = Identity(account?.uid)
