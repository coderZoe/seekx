package com.coderzoe.seekx.data

import android.content.Context
import com.coderzoe.seekx.core.CurrentUser
import com.coderzoe.seekx.core.SiteTokens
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

/** 本机记账号的那一块，和里面的键 */
private const val FILE = "session"
private const val ACCOUNTS_KEY = "accounts"

/** 一个身份：当前账号的 uid，没登录时 uid 为 null，没登录也算一个身份。属于账号的本机数据按身份分开 */
internal data class Identity(val uid: Long?)

/** 手机上记着的一个账号：站点上的资料、登录是不是已失效，和它的登录（站点的 Cookie、站点令牌） */
@Serializable
internal data class AccountRecord(
    val uid: Long,
    val name: String?,
    val level: Int,
    val admin: Boolean,
    val expired: Boolean,
    @Serializable(with = SiteCookieList::class) val cookies: List<SiteCookie>,
    val tokens: SiteTokens,
) {
    val user: CurrentUser get() = CurrentUser(uid, name, level, admin)

    /** 换上站点给的新资料 */
    fun with(user: CurrentUser) = copy(name = user.name, level = user.level, admin = user.admin)
}

/** 存在本机的一列账号，一个一个读：一个读不出来不连累别的 */
private object AccountList : LenientList<AccountRecord>(AccountRecord.serializer())

/** 手机上记着的账号（按加进来的先后）和当前是哪一个，没登录时 current 为 null；loggedOutCookies 是没登录时发请求带的 Cookie */
@Serializable
internal data class Accounts(
    @Serializable(with = AccountList::class) val list: List<AccountRecord> = emptyList(),
    val current: Long? = null,
    @Serializable(with = SiteCookieList::class) val loggedOutCookies: List<SiteCookie> = emptyList(),
) {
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

    /** 手机上记着的这个账号，没有时为 null */
    fun account(uid: Long): AccountRecord? = synchronized(lock) { stored.find(uid) }

    /** owner 发请求带的 Cookie：owner 是账号的 uid，null 是没登录时的；手机上没记着这个账号时没有 */
    fun cookies(owner: Long?): List<SiteCookie> = synchronized(lock) {
        if (owner == null) stored.loggedOutCookies else stored.find(owner)?.cookies.orEmpty()
    }

    /** 改 owner 的 Cookie；手机上没记着这个账号时不改 */
    fun updateCookies(owner: Long?, change: (List<SiteCookie>) -> List<SiteCookie>) {
        synchronized(lock) {
            if (owner == null) {
                set(stored.copy(loggedOutCookies = change(stored.loggedOutCookies)))
            } else {
                stored.find(owner)?.let { set(stored.replacing(it.copy(cookies = change(it.cookies)))) }
            }
        }
    }

    /** 换上 uid 这个账号的新站点令牌；手机上没记着它时不换 */
    fun updateTokens(uid: Long, tokens: SiteTokens) {
        synchronized(lock) {
            stored.find(uid)?.let { set(stored.replacing(it.copy(tokens = tokens))) }
        }
    }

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

    /** 登录成功：user 带着这次登录的 cookies 和 tokens，没记着时加到最后，记着时换上这次的登录，再换成当前账号 */
    fun signIn(user: CurrentUser, cookies: List<SiteCookie>, tokens: SiteTokens) = synchronized(lock) {
        logins++
        val account = AccountRecord(user.uid, user.name, user.level, user.admin, expired = false, cookies, tokens)
        val next = if (stored.find(user.uid) == null) stored.copy(list = stored.list + account) else stored.replacing(account)
        set(next.copy(current = user.uid))
    }

    /** 换成记着的 uid 这个账号，null 是没登录 */
    fun select(uid: Long?) = synchronized(lock) {
        logins++
        set(stored.copy(current = uid?.takeIf { stored.find(it) != null }))
    }

    /** 不再记着 uid 这个账号，连同它的登录；它是当前账号时换成剩下的第一个，没有了就是没登录。返回去掉的那个，没记着时为 null */
    fun remove(uid: Long): AccountRecord? {
        synchronized(lock) {
            val removed = stored.find(uid) ?: return null
            val left = stored.list - removed
            val wasCurrent = stored.current == uid
            if (wasCurrent) logins++
            set(stored.copy(list = left, current = if (wasCurrent) left.firstOrNull()?.uid else stored.current))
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
        saved.edit().putString(ACCOUNTS_KEY, LocalJson.encodeToString(Accounts.serializer(), next)).apply()
    }

    private fun read(): Accounts {
        val text = saved.getString(ACCOUNTS_KEY, null) ?: return Accounts()
        return try {
            LocalJson.decodeFromString(Accounts.serializer(), text)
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
