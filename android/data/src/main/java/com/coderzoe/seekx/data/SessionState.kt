package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.CurrentUser

/** 手机上记着的一个账号，切换账号的列表里一行：站点上的资料，和它的登录是不是已失效 */
data class SavedAccount(val user: CurrentUser, val expired: Boolean)

/** 登录状态：app 记着的当前账号，和站点还认不认它的登录 */
sealed interface SessionState {
    /** 当前账号，登录已失效的也算；没登录时为 null */
    val account: CurrentUser? get() = null

    /** 登录着、能向站点做事的账号；没登录或登录已失效时为 null */
    val user: CurrentUser? get() = null

    /** 我的等级：只算登录着的账号，没登录和登录已失效都算 0 */
    val level: Int get() = user?.level ?: 0

    /** uid 是不是登录着的账号 */
    fun isMe(uid: Long?): Boolean = uid != null && uid == user?.uid

    data object LoggedOut : SessionState

    data class LoggedIn(override val user: CurrentUser) : SessionState {
        override val account: CurrentUser get() = user
    }

    /** 站点不再认当前账号的登录：站点页面说没登录，或者说登录的是别人 */
    data class Expired(override val account: CurrentUser) : SessionState {
        companion object {
            /** 登录已失效时给用户看的那句话 */
            const val MESSAGE = "登录已失效，请重新登录"
        }
    }
}
