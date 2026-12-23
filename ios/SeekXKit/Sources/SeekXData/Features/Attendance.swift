@_spi(SiteAccess) import SeekXCore
import Combine
import Foundation

private let autoKey = "attendance.auto"
private let randomKey = "attendance.random"

/// 自动签到的设置，按账号记：开没开，签哪种
public struct AutoCheckIn: Hashable, Sendable {
    public let enabled: Bool
    public let kind: CheckInKind
}

/// 按账号存在本机的自动签到设置
struct AutoCheckInSetting {
    private let defaults = UserDefaults.standard

    /// uid 这个账号记着的：没记过时是手动、上次选的是试试手气
    func read(_ uid: Int) -> AutoCheckIn {
        let random = defaults.object(forKey: AccountDefaults.key(randomKey, uid)) as? Bool ?? true
        return AutoCheckIn(enabled: defaults.bool(forKey: AccountDefaults.key(autoKey, uid)), kind: random ? .random : .fixed)
    }

    func save(_ value: AutoCheckIn, _ uid: Int) {
        defaults.set(value.enabled, forKey: AccountDefaults.key(autoKey, uid))
        defaults.set(value.kind == .random, forKey: AccountDefaults.key(randomKey, uid))
    }
}

/// 签到、今天的进度和今天的签到排行榜，和网页一致：进度和排行榜第一页一起取，只放在内存里，换了账号或退出时回到还没取。
/// 开着自动签到时，每次取到进度发现还没签就在后台签一次；打开 app、登录、重新登录时，开着自动签到就取一次进度
public final class Attendance: ObservableObject {
    /// 今天的进度，没登录或还没取到时为 nil
    @Published public private(set) var today: TodayProgress?

    /// 今天签到排行榜的第一页，和今天的进度一起取；没登录或还没取到时为 nil。后面的页见 `boardPage`
    @Published public private(set) var board: CheckInBoard?

    /// 当前账号的自动签到设置，没登录时为 nil
    @Published public private(set) var autoCheckIn: AutoCheckIn?

    private let site: SiteClient
    private let sessionStore: SessionStore
    private let wallet: Wallet
    private let saved = AutoCheckInSetting()

    /// 正在后台自动签到，同一时间只签一份
    private var autoSigning = false

    init(site: SiteClient, sessionStore: SessionStore, wallet: Wallet) {
        self.site = site
        self.sessionStore = sessionStore
        self.wallet = wallet
        autoCheckIn = sessionStore.identity.uid.map(saved.read)
        sessionStore.followIdentity { [weak self] who in
            self?.today = nil
            self?.board = nil
            self?.autoCheckIn = who.uid.flatMap { self?.saved.read($0) }
        }
        sessionStore.followLogin { [weak self] uid in
            if uid != nil { self?.refreshForAutoCheckIn() }
        }
        if sessionStore.user != nil { refreshForAutoCheckIn() }
    }

    /// 重新取今天的进度和排行榜第一页，返回排行榜第一页；开着自动签到、今天还没签时在后台签一次，不等它签完
    @discardableResult
    public func refreshToday() async throws -> CheckInBoard {
        let board = try await fetchToday()
        checkInIfDue()
        return board
    }

    /// 选签到方式：kind 为 nil 是手动（关掉自动签到，记着上次选的那种），不为 nil 是用这种自动签到，今天还没签就马上在后台签一次
    public func setCheckInWay(_ kind: CheckInKind?) {
        guard let uid = sessionStore.identity.uid, let auto = autoCheckIn else { return }
        let next = kind.map { AutoCheckIn(enabled: true, kind: $0) } ?? AutoCheckIn(enabled: false, kind: auto.kind)
        autoCheckIn = next
        saved.save(next, uid)
        checkInIfDue()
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

    private func fetchToday() async throws -> CheckInBoard {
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

    /// 打开 app、登录、重新登录时：登录着的账号开着自动签到就在后台取一次进度，没签的话由 `refreshToday` 接着签
    private func refreshForAutoCheckIn() {
        guard autoCheckIn?.enabled == true else { return }
        Task {
            do {
                try await SiteWork.run(.prefetch("自动签到前取今天的进度")) { try await refreshToday() }
            } catch {
                if !(error is CancellationError) { Diagnostics.failed("自动签到前取今天的进度", error) }
            }
        }
    }

    /// 开着自动签到、进度说今天还没签时，在后台签一次再重新取进度；同一时间只签一份，结果和失败原因只记日志，不提示
    private func checkInIfDue() {
        guard let auto = autoCheckIn, auto.enabled, let today, today.checkIn == nil, !autoSigning else { return }
        autoSigning = true
        Task {
            defer { autoSigning = false }
            do {
                try await SiteWork.run(.prefetch("自动签到")) {
                    if case .refused(let reason) = try await checkIn(auto.kind) { Diagnostics.refused("自动签到", reason) }
                    _ = try await fetchToday()
                }
            } catch {
                if !(error is CancellationError) { Diagnostics.failed("自动签到", error) }
            }
        }
    }
}
