@_spi(SiteAccess) import SeekXCore
import Observation

/// 屏蔽名单上的人，按屏蔽的先后
public struct BlockedUsers: Sendable {
    public let members: [SiteUser]
    private let uids: Set<Int>

    init(_ members: [SiteUser]) {
        self.members = members
        uids = Set(members.compactMap(\.uid))
    }

    func contains(_ uid: Int) -> Bool { uids.contains(uid) }
}

/// 屏蔽名单现在的样子
public enum BlockList: Sendable {
    /// 没登录，没有名单，谁都没被屏蔽
    case loggedOut
    /// 正在取
    case loading
    /// 没取到，带着给用户看的原因
    case failed(String)
    /// 取到了
    case loaded(BlockedUsers)

    /// 这个人有没有被屏蔽；名单还没取到时不知道，为 nil
    public func isBlocked(_ uid: Int?) -> Bool? {
        switch self {
        case .loggedOut: false
        case .loading, .failed: nil
        case .loaded(let users): uid.map(users.contains) ?? false
        }
    }

    /// 藏不藏这个人的帖子和楼层：名单上有才藏，名单还没取到时不藏
    public func hides(_ uid: Int?) -> Bool { isBlocked(uid) == true }
}

/// 我的屏蔽名单，和网页同一份，只放在内存里：打开 app、登录、重新登录时登录着就在后台取一份，换了账号或退出时旧名单作废；作者在名单里的帖子和楼层不显示
@Observable
public final class Blocks {
    public private(set) var list: BlockList

    @ObservationIgnored private let site: SiteClient
    @ObservationIgnored private let sessionStore: SessionStore
    @ObservationIgnored private var loading: Task<Void, Never>?

    init(site: SiteClient, sessionStore: SessionStore) {
        self.site = site
        self.sessionStore = sessionStore
        list = Self.initial(sessionStore.identity)
        sessionStore.followIdentity { [weak self] who in
            self?.loading?.cancel()
            self?.list = Self.initial(who)
        }
        sessionStore.followLogin { [weak self] uid in
            if uid != nil { self?.load() }
        }
        if sessionStore.user != nil { load() }
    }

    /// 有地方开始看名单时调：上次没取到的话再取一次
    public func retryIfFailed() {
        if case .failed = list, sessionStore.user != nil { load() }
    }

    private static func initial(_ who: Identity) -> BlockList { who.uid == nil ? .loggedOut : .loading }

    private func load() {
        loading?.cancel()
        let owner = sessionStore.identity
        list = .loading
        loading = Task {
            let next: BlockList
            do {
                let members = try await SiteWork.run(.prefetch("屏蔽名单")) {
                    try await site.read(NodeSeek.blockListUrl) { try NodeSeek.parseBlockList($0) }
                }
                next = .loaded(BlockedUsers(members))
            } catch is CancellationError {
                return
            } catch {
                next = .failed(error.userMessage)
            }
            if sessionStore.identity == owner { list = next }
        }
    }
}
