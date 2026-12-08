@_spi(SiteAccess) import SeekXCore
import Observation

/// 签到、今天的进度和今天的签到排行榜，和网页一致：进度和排行榜第一页一起取，只放在内存里，换了账号或退出时回到还没取
@Observable
public final class Attendance {
    /// 今天的进度，没登录或还没取到时为 nil
    public private(set) var today: TodayProgress?

    /// 今天签到排行榜的第一页，和今天的进度一起取；没登录或还没取到时为 nil。后面的页见 `boardPage`
    public private(set) var board: CheckInBoard?

    @ObservationIgnored private let site: SiteClient
    @ObservationIgnored private let sessionStore: SessionStore
    @ObservationIgnored private let wallet: Wallet

    init(site: SiteClient, sessionStore: SessionStore, wallet: Wallet) {
        self.site = site
        self.sessionStore = sessionStore
        self.wallet = wallet
        sessionStore.followIdentity { [weak self] _ in
            self?.today = nil
            self?.board = nil
        }
    }

    /// 重新取今天的进度和排行榜第一页，返回排行榜第一页
    @discardableResult
    public func refreshToday() async throws -> CheckInBoard {
        _ = try sessionStore.requireUser("登录后才能看今天的进度")
        let owner = sessionStore.identity
        let (progress, board) = try await site.read([NodeSeek.todayProgressUrl, NodeSeek.checkInBoardUrl(1)]) { texts in
            let board = try NodeSeek.parseCheckInBoard(texts[1], page: 1)
            return (try NodeSeek.parseTodayProgress(texts[0], board: board), board)
        }
        if owner == sessionStore.identity {
            today = progress
            self.board = board
        }
        return board
    }

    /// 今天签到排行榜的第 page 页，从 2 起，第一页由 `refreshToday` 取
    public func boardPage(_ page: Int) async throws -> CheckInBoard {
        try await site.read(NodeSeek.checkInBoardUrl(page)) { try NodeSeek.parseCheckInBoard($0, page: page) }
    }

    /// 签到，签上时钱包里的鸡腿数换成签到后的数；站点回答了之后今天的进度变了，由调用的地方接着 `refreshToday`
    public func checkIn(_ kind: CheckInKind) async throws -> CheckInResult {
        _ = try sessionStore.requireUser("登录后才能签到")
        let owner = sessionStore.identity
        let result = try NodeSeek.parseCheckIn(try await site.post(NodeSeek.checkInRequest(kind)))
        if case .done(_, let coin?) = result, owner == sessionStore.identity {
            wallet.adjust { Balance(coin: coin, stardust: $0.stardust) }
        }
        return result
    }

    /// 今天免费投喂鸡腿用了几次、一共几次：投喂前和网页一样每次现查
    public func freeLikes() async throws -> FreeLikes {
        try await site.read(NodeSeek.freeLikeUrl) { try NodeSeek.parseFreeLikes($0) }
    }
}
