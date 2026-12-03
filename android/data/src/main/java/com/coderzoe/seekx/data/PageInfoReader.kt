package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.MyAccount
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.PageInfo

/** 站点页面里带的信息：登录用户交给登录状态核对，是当前账号时余额、收藏数、未读数交给各自管它的地方；分区交给分区 */
internal class PageInfoReader(
    private val sessionStore: SessionStore,
    private val wallet: Wallet,
    private val collections: Collections,
    private val unread: Unread,
    private val categories: Categories,
) {
    /** 读页面带的信息，sentAt 是请求发出前的 [SessionStore.logins]；页面没有这段数据时返回 null */
    fun read(html: String, sentAt: Int): PageInfo? = NodeSeek.parsePageInfo(html)?.also { info ->
        val account = info.account
        if (sessionStore.siteSays(account?.user, sentAt) && account != null) take(account)
        categories.take(info.categories)
    }

    /** 当前账号的余额、收藏数和未读数 */
    fun take(account: MyAccount) {
        val owner = sessionStore.identity
        wallet.update(owner, account.balance)
        collections.update(owner, account.collections)
        unread.update(owner, account.unread)
    }
}
