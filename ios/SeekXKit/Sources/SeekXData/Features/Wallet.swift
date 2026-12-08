@_spi(SiteAccess) import SeekXCore
import Observation

/// 我的鸡腿和星辰：余额只放在内存里，跟着站点页面、自己的资料、表态和付款更新；换了账号或退出时回到不知道
@Observable
public final class Wallet {
    /// 现在的余额，没登录或还不知道时为 nil
    public private(set) var balance: Balance?

    init(sessionStore: SessionStore) {
        sessionStore.followIdentity { [weak self] _ in self?.balance = nil }
    }

    /// 站点给了当前账号完整的余额
    func update(_ balance: Balance) {
        self.balance = balance
    }

    /// 站点只给了变化后的一部分，在已知的余额上改；还不知道余额时不改
    func adjust(_ change: (Balance) -> Balance) {
        balance = balance.map(change)
    }
}
