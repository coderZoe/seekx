@_spi(SiteAccess) import SeekXCore
import Foundation

/// 开奖结果：中奖名单、我中没中，me 是现在登录的 uid（没登录时为 nil），名单里标出我自己用
public struct LotteryResult: Sendable {
    public let entries: [LotteryEntry]
    public let outcome: LotteryOutcome
    public let me: Int?
}

/// 抽奖开奖，和网页一样在本机算：向站点要楼层名单，向 drand 要随机数（只带轮次，不带 Cookie），再按网页的算法算出中奖名单
public final class Lotteries {
    private let site: SiteClient
    private let sessionStore: SessionStore

    init(site: SiteClient, sessionStore: SessionStore) {
        self.site = site
        self.sessionStore = sessionStore
    }

    /// 开奖，没做成时给用户看的说明前面带上"开奖"，站点拒绝时用站点的原话
    public func draw(_ draw: LotteryDraw) async throws -> LotteryResult {
        try await failing("开奖") {
            let floors = try await site.read(NodeSeek.lotteryFloorsUrl(draw)) { try NodeSeek.parseLotteryFloors($0) }
            let reply = try await site.outside(URLRequest(url: URL(string: NodeSeek.lotteryRandomnessUrl(draw))!), sendsCookies: false)
            let randomness = try NodeSeek.parseLotteryRandomness(reply.text)
            let entries = await Self.compute(draw, floors, randomness)
            let me = sessionStore.user?.uid
            return LotteryResult(entries: entries, outcome: NodeSeek.lotteryOutcome(entries, me: me), me: me)
        }
    }

    /// 按网页的算法算中奖名单，在后台算
    @concurrent
    private nonisolated static func compute(_ draw: LotteryDraw, _ floors: [LotteryFloor], _ randomness: String) async -> [LotteryEntry] {
        NodeSeek.drawLottery(draw, floors: floors, randomness: randomness)
    }
}
