@_spi(SiteAccess) import SeekXCore

/// 收款码：查付款情况、按收款码付款，和网页一致，都要登录
public final class Payments {
    private let site: SiteClient
    private let sessionStore: SessionStore
    private let wallet: Wallet

    init(site: SiteClient, sessionStore: SessionStore, wallet: Wallet) {
        self.site = site
        self.sessionStore = sessionStore
        self.wallet = wallet
    }

    /// 收到的付款和我付过没有：照网页同时分开查，哪一项查不到时那一项为 nil、记进日志；没登录时不查我付没付
    public func stats(_ code: ReceiveCode) async -> ReceiveStats {
        let me = sessionStore.session.account?.uid
        return await SiteWork.run(.interactive("收款码的付款情况")) {
            async let received = attempt("查收款码收到的付款") {
                try await site.read(NodeSeek.receivePaymentsUrl(code)) { try NodeSeek.parseReceivedPayments($0) }
            }
            async let paid = paid(code, me: me)
            return ReceiveStats(received: await received, paid: await paid)
        }
    }

    /// me 付过这个收款码没有，没登录、查不到时为 nil
    private func paid(_ code: ReceiveCode, me: Int?) async -> Bool? {
        guard let me else { return nil }
        return await attempt("查我付没付") {
            try await site.read(NodeSeek.myReceivePaymentsUrl(code, me: me)) { try NodeSeek.parseReceivePaid($0) }
        }
    }

    /// 插进正文的收款码，收款人是我；refId、amount 是生成页填的字，不能生成（不是数字、没登录）时为 nil
    public func snippet(refId: String, description: String, amount: String, onetime: Bool) -> String? {
        guard let me = sessionStore.user?.uid else { return nil }
        return NodeSeek.receiveSnippet(memberId: me, refId: refId, description: description, amount: amount, onetime: onetime)
    }

    /// 付款前向站点确认收款人，返回站点给的名字（没给时为 nil），付款面板里用它
    public func prepare(_ code: ReceiveCode) async throws -> String? {
        _ = try sessionStore.requireUser("登录后才能付款")
        return try NodeSeek.parsePaymentReceiver(try await site.post(NodeSeek.paymentPrepareRequest(code)))
    }

    /// 按收款码付款，转出后不可退回；付出去以后钱包里的星辰跟着减少
    public func pay(_ code: ReceiveCode) async throws {
        _ = try sessionStore.requireUser("登录后才能付款")
        let owner = sessionStore.identity
        try await transferring { try NodeSeek.checkPaid(try await site.post(NodeSeek.payRequest(code))) }
        if owner == sessionStore.identity {
            wallet.adjust { Balance(coin: $0.coin, stardust: $0.stardust - code.amount) }
        }
    }

    /// 查一项，查不到时为 nil、记进日志
    private func attempt<T>(_ what: String, _ read: () async throws -> T) async -> T? {
        do {
            return try await read()
        } catch {
            if !(error is CancellationError) { Diagnostics.failed(what, error) }
            return nil
        }
    }
}
