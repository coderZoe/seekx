package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.Balance
import com.coderzoe.seekx.core.CoinRecord
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.Page
import com.coderzoe.seekx.core.StardustRecord
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** 我的鸡腿和星辰：余额（只放在内存里）、从新到旧的鸡腿流水和星辰流水、给别人转星辰 */
class Wallet internal constructor(private val site: SiteClient, private val sessionStore: SessionStore, scope: CoroutineScope) {
    private val state = AccountState<Balance?>(sessionStore, scope) { null }

    /** 现在的余额，没登录或还不知道时为 null */
    val balance: StateFlow<Balance?> = state.value

    /** 向站点重新读一次余额 */
    suspend fun refresh() {
        val owner = sessionStore.identity
        val uid = sessionStore.requireUser("登录后才能看余额").uid
        val member = site.read(NodeSeek.memberUrl(uid), parse = NodeSeek::parseMember)
        update(owner, Balance(member.coin, member.stardust))
    }

    /** 转账前向站点确认收款人，返回站点给的名字，确认框里用它 */
    suspend fun prepareTransfer(uid: Long): String {
        sessionStore.requireUser("登录后才能转账")
        return NodeSeek.parseTransferReceiver(site.post(NodeSeek.transferPrepareRequest(uid)))
    }

    /** 给 uid 转 amount 星辰，转出后不可退回，站点拒绝时抛出 SiteRefusal。转出后余额里的星辰跟着减少 */
    suspend fun transfer(uid: Long, amount: Int) {
        sessionStore.requireUser("登录后才能转账")
        val owner = sessionStore.identity
        transferring { NodeSeek.checkTransferred(site.post(NodeSeek.transferRequest(uid, amount))) }
        adjust(owner) { it.copy(stardust = it.stardust - amount) }
    }

    /** 鸡腿流水的一页，page 是上一页给的 next，第一页不传。取第一页时同时重新读一次余额：记录页最上面的数和列表是同一刻的 */
    suspend fun coins(page: Int? = null): Page<CoinRecord, Int> {
        sessionStore.requireUser("登录后才能看鸡腿记录")
        val number = page ?: NodeSeek.FIRST_PAGE
        val records = suspend { site.read(NodeSeek.coinRecordsUrl(number)) { NodeSeek.parseCoinRecords(it, number) } }
        return if (page == null) withBalance(records) else records()
    }

    /** 星辰流水的一页，before 是上一页给的 next，第一页不传。取第一页时同时重新读一次余额，和鸡腿流水一样 */
    suspend fun stardust(before: Long? = null): Page<StardustRecord, Long> {
        val uid = sessionStore.requireUser("登录后才能看星辰记录").uid
        val records = suspend { site.read(NodeSeek.stardustRecordsUrl(uid, before), parse = NodeSeek::parseStardustRecords) }
        return if (before == null) withBalance(records) else records()
    }

    /** 取 read 的同时重新读一次余额，两样都取到才返回：页面上的余额和取到的内容是同一刻的 */
    internal suspend fun <T> withBalance(read: suspend () -> T): T = coroutineScope {
        launch { refresh() }
        read()
    }

    /** 站点给了 owner 这个身份完整的余额 */
    internal fun update(owner: Identity, balance: Balance) = state.update(owner) { balance }

    /** 站点只给了变化后的一部分，在已知的余额上改；还不知道余额时不改 */
    internal fun adjust(owner: Identity, change: (Balance) -> Balance) = state.update(owner) { it?.let(change) }
}
