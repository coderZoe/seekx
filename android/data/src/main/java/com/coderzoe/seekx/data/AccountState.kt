package com.coderzoe.seekx.data

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** 当前账号的一份只放在内存里的数据：换了账号或退出时回到 initial 给出的样子（参数是那个身份）；改的时候说明替哪个身份改，身份已经换了就不改 */
internal class AccountState<T>(private val sessionStore: SessionStore, scope: CoroutineScope, private val initial: (Identity) -> T) {
    private val lock = Any()

    /** 现在的数据属于哪个身份 */
    private var owner: Identity = sessionStore.identity
    private val state = MutableStateFlow(initial(owner))

    val value: StateFlow<T> = state

    /** 现在有几个地方在看 [value] */
    val subscribers: StateFlow<Int> = state.subscriptionCount

    init {
        sessionStore.followIdentity(scope) { who ->
            synchronized(lock) { if (owner != who) take(who, initial(who)) }
        }
    }

    /** 替 owner 这个身份改，已经不是现在的身份时不改 */
    fun update(owner: Identity, change: (T) -> T) {
        synchronized(lock) {
            if (owner != sessionStore.identity) return
            take(owner, change(if (this.owner == owner) state.value else initial(owner)))
        }
    }

    private fun take(who: Identity, value: T) {
        owner = who
        state.value = value
    }
}
