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

    /// 名单最后加上这个人
    func adding(_ uid: Int, _ name: String) -> BlockedUsers {
        contains(uid) ? self : BlockedUsers(members + [SiteUser(uid: uid, name: name)])
    }

    /// 名单去掉这个人
    func removing(_ uid: Int) -> BlockedUsers {
        contains(uid) ? BlockedUsers(members.filter { $0.uid != uid }) : self
    }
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

/// 我的屏蔽名单，和网页同一份，只放在内存里：打开 app、登录、重新登录时登录着就在后台取一份，在 app 里屏蔽或解除成功后直接改，
/// 换了账号或退出时旧名单作废；作者在名单里的帖子和楼层不显示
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

    /// 重新取名单：还没有名单时取不到就记成没取到；已经有名单时取的时候照常用旧的，取不到时旧的留着并抛出错误
    public func refresh() async throws {
        _ = try sessionStore.requireUser(loginMessage)
        guard case .loaded = list else {
            load(.current)
            await loading?.value
            return
        }
        let owner = sessionStore.identity
        let next = try await fetch()
        if sessionStore.identity == owner { list = .loaded(next) }
    }

    /// 屏蔽一个人，站点按名字屏蔽，成功后把这个人加进名单
    public func block(_ uid: Int, name: String) async throws {
        _ = try sessionStore.requireUser(loginMessage)
        let owner = sessionStore.identity
        try NodeSeek.checkAccepted(try await site.post(NodeSeek.blockRequest(name)))
        if sessionStore.identity == owner, case .loaded(let users) = list { list = .loaded(users.adding(uid, name)) }
    }

    /// 解除屏蔽，成功后把这个人从名单里去掉
    public func unblock(_ uid: Int) async throws {
        _ = try sessionStore.requireUser(loginMessage)
        let owner = sessionStore.identity
        try NodeSeek.checkAccepted(try await site.post(NodeSeek.unblockRequest(uid)))
        if sessionStore.identity == owner, case .loaded(let users) = list { list = .loaded(users.removing(uid)) }
    }

    private static func initial(_ who: Identity) -> BlockList { who.uid == nil ? .loggedOut : .loading }

    /// 取一份名单换上，取的时候名单是正在取；work 是这次算哪一类请求
    private func load(_ work: SiteWork = .prefetch("屏蔽名单")) {
        loading?.cancel()
        let owner = sessionStore.identity
        list = .loading
        loading = Task {
            let next: BlockList
            do {
                next = .loaded(try await SiteWork.run(work) { try await fetch() })
            } catch is CancellationError {
                return
            } catch {
                next = .failed(error.userMessage)
            }
            if sessionStore.identity == owner { list = next }
        }
    }

    private func fetch() async throws -> BlockedUsers {
        BlockedUsers(try await site.read(NodeSeek.blockListUrl) { try NodeSeek.parseBlockList($0) })
    }
}

private let loginMessage = "登录后才能屏蔽"
