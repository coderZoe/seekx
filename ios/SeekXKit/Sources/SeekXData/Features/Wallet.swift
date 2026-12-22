@_spi(SiteAccess) import SeekXCore
import Combine

/// 我的鸡腿和星辰：余额只放在内存里，跟着站点页面、自己的资料、表态和付款更新，换了账号或退出时回到不知道；从新到旧的鸡腿流水和星辰流水
public final class Wallet: ObservableObject {
    /// 现在的余额，没登录或还不知道时为 nil
    @Published public private(set) var balance: Balance?

    private let site: SiteClient
    private let sessionStore: SessionStore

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
        try await transferring { try NodeSeek.checkTransferred(try await site.post(NodeSeek.transferRequest(uid, amount: amount))) }
        if owner == sessionStore.identity { adjust { Balance(coin: $0.coin, stardust: $0.stardust - amount) } }
    }

    /// 鸡腿流水的一页，page 是上一页给的 next，第一页为 nil。取第一页时同时重新读一次余额：记录页最上面的数和列表是同一刻的
    public func coins(_ page: Int?) async throws -> ItemsPage<CoinRecord, Int> {
        _ = try sessionStore.requireUser("登录后才能看鸡腿记录")
        let number = page ?? NodeSeek.firstPage
        func records() async throws -> ItemsPage<CoinRecord, Int> {
            try await site.read(NodeSeek.coinRecordsUrl(number)) { try NodeSeek.parseCoinRecords($0, page: number) }
        }
        return page == nil ? try await withBalance(records) : try await records()
    }

    /// 星辰流水的一页，before 是上一页给的 next，第一页为 nil。取第一页时同时重新读一次余额，和鸡腿流水一样
    public func stardust(_ before: Int?) async throws -> ItemsPage<StardustRecord, Int> {
        let uid = try sessionStore.requireUser("登录后才能看星辰记录").uid
        func records() async throws -> ItemsPage<StardustRecord, Int> {
            try await site.read(NodeSeek.stardustRecordsUrl(uid, before: before)) { try NodeSeek.parseStardustRecords($0) }
        }
        return before == nil ? try await withBalance(records) : try await records()
    }

    /// 取 read 的同时重新读一次余额，两样都取到才返回：页面上的余额和取到的内容是同一刻的
    func withBalance<T: Sendable>(_ read: () async throws -> T) async throws -> T {
        async let balance: Void = refresh()
        let result = try await read()
        try await balance
        return result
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
