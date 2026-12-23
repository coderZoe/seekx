@_spi(SiteAccess) import SeekXCore
import Combine
import Foundation

/// 本机记账号的键
private let accountsKey = "session.accounts"

/// 一个身份：当前账号的 uid，没登录时 uid 为 nil，没登录也算一个身份。属于账号的本机数据按身份分开
struct Identity: Hashable, Sendable {
    let uid: Int?
}

/// 手机上记着的一个账号：站点上的资料、登录是不是已失效，和它的登录（站点的 Cookie、站点令牌）
struct AccountRecord: Codable, Hashable {
    let uid: Int
    var name: String?
    var level: Int
    var admin: Bool
    var expired: Bool
    var cookies: [SiteCookie]
    var tokens: SiteTokens

    var user: CurrentUser { CurrentUser(uid: uid, name: name, level: level, admin: admin) }

    /// 换上站点给的新资料
    func with(_ user: CurrentUser) -> AccountRecord {
        var next = self
        next.name = user.name
        next.level = user.level
        next.admin = user.admin
        return next
    }
}

/// 存在本机的格式（规矩见 `LocalData`）
extension AccountRecord {
    private enum CodingKeys: String, CodingKey {
        case uid = "uid", name = "name", level = "level", admin = "admin", expired = "expired", cookies = "cookies", tokens = "tokens"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        uid = try c.decode(Int.self, forKey: .uid)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        level = try c.decode(Int.self, forKey: .level)
        admin = try c.decode(Bool.self, forKey: .admin)
        expired = try c.decode(Bool.self, forKey: .expired)
        cookies = try c.decodeEach(SiteCookie.self, forKey: .cookies)
        tokens = try c.decode(SiteTokens.self, forKey: .tokens)
    }
}

/// 手机上记着的账号（按加进来的先后）和当前是哪一个，没登录时 current 为 nil；loggedOutCookies 是没登录时发请求带的 Cookie
struct Accounts: Codable, Equatable {
    var list: [AccountRecord] = []
    var current: Int?
    var loggedOutCookies: [SiteCookie] = []

    var currentAccount: AccountRecord? { current.flatMap(find) }

    func find(_ uid: Int) -> AccountRecord? { list.first { $0.uid == uid } }

    func replacing(_ account: AccountRecord) -> Accounts {
        var next = self
        next.list = list.map { $0.uid == account.uid ? account : $0 }
        return next
    }

    var session: SessionState {
        guard let account = currentAccount else { return .loggedOut }
        return account.expired ? .expired(account.user) : .loggedIn(account.user)
    }

    var shown: [SavedAccount] { list.map { SavedAccount(user: $0.user, expired: $0.expired) } }
}

/// 存在本机的格式（规矩见 `LocalData`）：账号一个一个读，一个读不出来不连累别的
extension Accounts {
    private enum CodingKeys: String, CodingKey {
        case list = "list", current = "current", loggedOutCookies = "loggedOutCookies"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        list = try c.decodeEach(AccountRecord.self, forKey: .list)
        current = try c.decodeIfPresent(Int.self, forKey: .current)
        loggedOutCookies = try c.decodeEach(SiteCookie.self, forKey: .loggedOutCookies)
    }
}

/// 手机上记着的一个账号，切换账号的列表里一行：站点上的资料，和它的登录是不是已失效
public struct SavedAccount: Hashable, Sendable {
    public let user: CurrentUser
    public let expired: Bool
}

/// 登录状态：app 记着的当前账号，和站点还认不认它的登录
public enum SessionState: Hashable, Sendable {
    case loggedOut
    case loggedIn(CurrentUser)
    /// 站点不再认当前账号的登录：站点页面说没登录，或者说登录的是别人
    case expired(CurrentUser)

    /// 登录已失效时给用户看的那句话
    public static let expiredMessage = "登录已失效，请重新登录"

    /// 当前账号，登录已失效的也算；没登录时为 nil
    public var account: CurrentUser? {
        switch self {
        case .loggedOut: nil
        case .loggedIn(let user), .expired(let user): user
        }
    }

    /// 登录着、能向站点做事的账号；没登录或登录已失效时为 nil
    public var user: CurrentUser? {
        if case .loggedIn(let user) = self { return user }
        return nil
    }

    /// 我的等级：只算登录着的账号，没登录和登录已失效都算 0
    public var level: Int { user?.level ?? 0 }

    /// uid 是不是登录着的账号
    public func isMe(_ uid: Int?) -> Bool { uid != nil && uid == user?.uid }

    var identity: Identity { Identity(uid: account?.uid) }
}

/// 登录状态：手机上记着的账号和当前是哪一个，由 app 自己记在本机，登录成功时加进来或换上新的登录、退出时去掉，打开 app 时读出来；
/// 站点页面说的登录用户只用来更新当前账号的资料，对不上时当前账号的登录已失效。要显示登录状态的界面盯着它
public final class SessionStore: ObservableObject {
    private let defaults = UserDefaults.standard
    private var stored: Accounts

    /// 现在的登录状态
    @Published public private(set) var session: SessionState

    /// 手机上记着的账号，按加进来的先后
    @Published public private(set) var accounts: [SavedAccount]

    /// 登录、退出、换账号了几次：请求发出前记下，回来时还是这个数，才说明这期间用的 Cookie 没换过
    private(set) var logins = 0

    /// 登录着的账号刚失效时发出
    let expired = Signal()

    /// 登录、退出、换账号时发出
    let loginChanged = Signal()

    private var identityFollowers: [(Identity) -> Void] = []
    private var loginFollowers: [(Int?) -> Void] = []

    init() {
        let saved = Self.read(UserDefaults.standard)
        stored = saved
        session = saved.session
        accounts = saved.shown
    }

    /// 登录着的账号，没登录或登录已失效时为 nil
    var user: CurrentUser? { session.user }

    /// 现在的身份
    var identity: Identity { session.identity }

    /// 手机上记着的这个账号，没有时为 nil
    func account(_ uid: Int) -> AccountRecord? { stored.find(uid) }

    /// owner 发请求带的 Cookie：owner 是账号的 uid，nil 是没登录时的；手机上没记着这个账号时没有
    func cookies(of owner: Int?) -> [SiteCookie] {
        guard let owner else { return stored.loggedOutCookies }
        return stored.find(owner)?.cookies ?? []
    }

    /// 改 owner 的 Cookie；手机上没记着这个账号时不改
    func updateCookies(of owner: Int?, _ change: ([SiteCookie]) -> [SiteCookie]) {
        var next = stored
        if let owner {
            guard var account = stored.find(owner) else { return }
            account.cookies = change(account.cookies)
            next = stored.replacing(account)
        } else {
            next.loggedOutCookies = change(stored.loggedOutCookies)
        }
        set(next)
    }

    /// 换上 uid 这个账号的新站点令牌；手机上没记着它时不换
    func updateTokens(of uid: Int, _ tokens: SiteTokens) {
        guard var account = stored.find(uid) else { return }
        account.tokens = tokens
        set(stored.replacing(account))
    }

    /// 身份变了（登录、退出、换账号）时马上调 action，参数是新的身份
    func followIdentity(_ action: @escaping (Identity) -> Void) {
        identityFollowers.append(action)
    }

    /// 登录着的账号变了时马上调 action：登录、退出、换账号、登录失效和重新登录，参数是登录着的账号的 uid，没有时为 nil
    func followLogin(_ action: @escaping (Int?) -> Void) {
        loginFollowers.append(action)
    }

    /// 登录着的账号；没登录或登录已失效时抛出 `loginRequired`，没登录时 message 是给用户看的原因
    func requireUser(_ message: String) throws -> CurrentUser {
        switch session {
        case .loggedIn(let user): return user
        case .expired: throw DataError.loginRequired(SessionState.expiredMessage)
        case .loggedOut: throw DataError.loginRequired(message)
        }
    }

    /// 登录成功：user 带着这次登录的 cookies 和 tokens，没记着时加到最后，记着时换上这次的登录，再换成当前账号
    func signIn(_ user: CurrentUser, cookies: [SiteCookie], tokens: SiteTokens) {
        logins += 1
        let account = AccountRecord(uid: user.uid, name: user.name, level: user.level, admin: user.admin, expired: false, cookies: cookies, tokens: tokens)
        let known = stored.find(user.uid) != nil
        var next = known ? stored.replacing(account) : stored
        if !known { next.list.append(account) }
        next.current = user.uid
        set(next)
    }

    /// 换成记着的 uid 这个账号，nil 是没登录
    func select(_ uid: Int?) {
        logins += 1
        var next = stored
        next.current = uid.flatMap { stored.find($0) == nil ? nil : $0 }
        set(next)
    }

    /// 不再记着 uid 这个账号，连同它的登录；它是当前账号时换成剩下的第一个，没有了就是没登录。返回去掉的那个，没记着时为 nil
    @discardableResult
    func remove(_ uid: Int) -> AccountRecord? {
        guard let removed = stored.find(uid) else { return nil }
        var next = stored
        next.list = stored.list.filter { $0.uid != uid }
        if stored.current == uid {
            logins += 1
            next.current = next.list.first?.uid
        }
        set(next)
        return removed
    }

    /// 站点页面说的登录用户（nil 是没登录），sentAt 是请求发出前的 `logins`，这期间登录、退出、换过账号时不算数。
    /// 说的是当前账号时更新它的资料（标成失效的也恢复），返回 true；当前有账号、页面却说没登录或是别人时，这个账号的登录已失效；没有当前账号时不管页面说的是谁
    func siteSays(_ user: CurrentUser?, sentAt: Int) -> Bool {
        guard sentAt == logins, var account = stored.currentAccount else { return false }
        guard let user, user.uid == account.uid else {
            if !account.expired { expired.send() }
            account.expired = true
            set(stored.replacing(account))
            return false
        }
        account = account.with(user)
        account.expired = false
        set(stored.replacing(account))
        return true
    }

    /// 记着的 uid 这个账号的新资料：change 从现在的资料改出新的，没记着时不管
    func refresh(_ uid: Int, change: (CurrentUser) -> CurrentUser) {
        guard let account = stored.find(uid) else { return }
        set(stored.replacing(account.with(change(account.user))))
    }

    private func set(_ next: Accounts) {
        guard next != stored else { return }
        let before = session
        stored = next
        if session != next.session { session = next.session }
        if accounts != next.shown { accounts = next.shown }
        do {
            defaults.set(try JSONEncoder().encode(next), forKey: accountsKey)
        } catch {
            Diagnostics.failed("存记着的账号", error)
        }
        if session.identity != before.identity { identityFollowers.forEach { $0(session.identity) } }
        if session.user?.uid != before.user?.uid { loginFollowers.forEach { $0(session.user?.uid) } }
    }

    private static func read(_ defaults: UserDefaults) -> Accounts {
        guard let data = defaults.data(forKey: accountsKey) else { return Accounts() }
        do {
            return try JSONDecoder().decode(Accounts.self, from: data)
        } catch {
            Diagnostics.failed("读记着的账号", error)
            return Accounts()
        }
    }
}

/// 一件事发生了，告诉每个在听的：每次 `events()` 是一个新的听众，只收到开始听以后发生的
final class Signal {
    private var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]

    func send() {
        listeners.values.forEach { $0.yield() }
    }

    func events() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.listeners[id] = nil }
        }
        return stream
    }
}
