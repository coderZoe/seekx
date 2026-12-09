@_spi(SiteAccess) import SeekXCore

/// 我的邀请码和购买邀请码，和网页的邀请页一致，都要登录
public final class Invites {
    private let site: SiteClient
    private let sessionStore: SessionStore
    private let wallet: Wallet

    init(site: SiteClient, sessionStore: SessionStore, wallet: Wallet) {
        self.site = site
        self.sessionStore = sessionStore
        self.wallet = wallet
    }

    /// 我的邀请码的一页，page 是上一页给的 next，第一页为 nil
    public func codes(_ page: Int?) async throws -> ItemsPage<InviteCode, Int> {
        _ = try sessionStore.requireUser("登录后才能看邀请码")
        let number = page ?? NodeSeek.firstPage
        return try await site.read(NodeSeek.inviteCodesUrl(number)) { try NodeSeek.parseInviteCodes($0, page: number) }
    }

    /// 现在能用什么买、各要多少，站点没开放的付法不在里面。同时重新读一次余额：邀请页买的那块写着我有多少、够不够买，要和价格是同一刻的
    public func prices() async throws -> [InvitePayment: Int] {
        _ = try sessionStore.requireUser("登录后才能买邀请码")
        let prices = try await site.read(NodeSeek.invitePricesUrl) { try NodeSeek.parseInvitePrices($0) }
        try await wallet.refresh()
        return prices
    }

    /// 买一个邀请码，买了不能退。成功后钱包里的鸡腿或星辰换成买完剩下的数，站点拒绝时抛出 `SiteRefusal`
    public func buy(_ payment: InvitePayment) async throws {
        _ = try sessionStore.requireUser("登录后才能买邀请码")
        let owner = sessionStore.identity
        guard let left = try NodeSeek.parseInviteBought(try await site.post(NodeSeek.buyInviteRequest(payment)), payment: payment) else { return }
        if owner == sessionStore.identity { wallet.adjust { $0.with(payment, left) } }
    }
}
