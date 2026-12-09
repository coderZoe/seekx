@_spi(SiteAccess) import SeekXCore
import Observation

/// 我的鸡腿和星辰：余额只放在内存里，跟着站点页面、自己的资料、表态和付款更新，换了账号或退出时回到不知道；从新到旧的鸡腿流水和星辰流水
@Observable
public final class Wallet {
    /// 现在的余额，没登录或还不知道时为 nil
    public private(set) var balance: Balance?

    @ObservationIgnored private let site: SiteClient
    @ObservationIgnored private let sessionStore: SessionStore

    init(site: SiteClient, sessionStore: SessionStore) {
        self.site = site
        self.sessionStore = sessionStore
        sessionStore.followIdentity { [weak self] _ in self?.balance = nil }
    }

    /// 转账前向站点确认收款人，返回站点给的名字，确认框里用它
    public func prepareTransfer(_ uid: Int) async throws -> String {
        _ = try sessionStore.requireUser("登录后才能转账")
        return try NodeSeek.parseTransferReceiver(try await site.post(NodeSeek.transferPrepareRequest(uid)))
    }

    /// 给 uid 转 amount 星辰，转出后不可退回，站点拒绝时抛出站点的原话。转出后余额里的星辰跟着减少
    public func transfer(_ uid: Int, amount: Int) async throws {
        _ = try sessionStore.requireUser("登录后才能转账")
        let owner = sessionStore.identity
        try NodeSeek.checkTransferred(try await site.post(NodeSeek.transferRequest(uid, amount: amount)))
        if owner == sessionStore.identity { adjust { Balance(coin: $0.coin, stardust: $0.stardust - amount) } }
    }

    /// 鸡腿流水的一页，page 是上一页给的 next，第一页为 nil。取第一页时重新读一次余额：记录页最上面的数和列表是同一刻的
    public func coins(_ page: Int?) async throws -> ItemsPage<CoinRecord, Int> {
        _ = try sessionStore.requireUser("登录后才能看鸡腿记录")
        let number = page ?? NodeSeek.firstPage
        let records = try await site.read(NodeSeek.coinRecordsUrl(number)) { try NodeSeek.parseCoinRecords($0, page: number) }
        if page == nil { try await refresh() }
        return records
    }

    /// 星辰流水的一页，before 是上一页给的 next，第一页为 nil。取第一页时重新读一次余额，和鸡腿流水一样
    public func stardust(_ before: Int?) async throws -> ItemsPage<StardustRecord, Int> {
        let uid = try sessionStore.requireUser("登录后才能看星辰记录").uid
        let records = try await site.read(NodeSeek.stardustRecordsUrl(uid, before: before)) { try NodeSeek.parseStardustRecords($0) }
        if before == nil { try await refresh() }
        return records
    }

    /// 站点给了当前账号完整的余额
    func update(_ balance: Balance) {
        self.balance = balance
    }

    /// 站点只给了变化后的一部分，在已知的余额上改；还不知道余额时不改
    func adjust(_ change: (Balance) -> Balance) {
        balance = balance.map(change)
    }

    /// 向站点重新读一次余额
    public func refresh() async throws {
        let owner = sessionStore.identity
        let uid = try sessionStore.requireUser("登录后才能看余额").uid
        let member = try await site.read(NodeSeek.memberUrl(uid)) { try NodeSeek.parseMember($0) }
        if owner == sessionStore.identity { balance = Balance(coin: member.coin, stardust: member.stardust) }
    }
}
