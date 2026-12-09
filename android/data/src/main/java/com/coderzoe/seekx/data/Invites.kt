package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.InviteCode
import com.coderzoe.seekx.core.InvitePayment
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.Page

/** 我的邀请码和购买邀请码，和网页的邀请页一致 */
class Invites internal constructor(private val site: SiteClient, private val sessionStore: SessionStore, private val wallet: Wallet) {
    /** 我的邀请码的一页，page 是上一页给的 next，第一页不传 */
    suspend fun codes(page: Int? = null): Page<InviteCode, Int> {
        sessionStore.requireUser("登录后才能看邀请码")
        val number = page ?: NodeSeek.FIRST_PAGE
        return site.read(NodeSeek.inviteCodesUrl(number)) { NodeSeek.parseInviteCodes(it, number) }
    }

    /** 现在能用什么买、各要多少，站点没开放的付法不在里面。同时重新读一次余额：邀请页买的那块写着我有多少、够不够买，要和价格是同一刻的 */
    suspend fun prices(): Map<InvitePayment, Int> {
        sessionStore.requireUser("登录后才能买邀请码")
        val prices = site.read(NodeSeek.INVITE_PRICES_URL, parse = NodeSeek::parseInvitePrices)
        wallet.refresh()
        return prices
    }

    /** 买一个邀请码，买了不能退。成功后钱包里的鸡腿或星辰换成买完剩下的数，站点拒绝时抛出 SiteRefusal */
    suspend fun buy(payment: InvitePayment) {
        sessionStore.requireUser("登录后才能买邀请码")
        val owner = sessionStore.identity
        val left = NodeSeek.parseInviteBought(site.post(NodeSeek.buyInviteRequest(payment)), payment) ?: return
        wallet.adjust(owner) { it.with(payment, left) }
    }
}
