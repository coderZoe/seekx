@_spi(SiteAccess) import SeekXCore
import Foundation

/// 一个 Cookie：domain 开头带点的给这个域名和它的子域名，不带点的只给这一个主机；expires 为 nil 时不过期，一直带到站点换掉它
struct SiteCookie: Codable, Hashable, Sendable {
    let name: String
    let value: String
    let domain: String
    let path: String
    let expires: Date?
    let secure: Bool
    let httpOnly: Bool

    init(_ cookie: HTTPCookie) {
        name = cookie.name
        value = cookie.value
        domain = cookie.domain.lowercased()
        path = cookie.path
        expires = cookie.expiresDate
        secure = cookie.isSecure
        httpOnly = cookie.isHTTPOnly
    }

    /// 回复里给 url 的 Cookie
    static func received(_ response: HTTPURLResponse, for url: URL) -> [SiteCookie] {
        let fields = response.allHeaderFields.reduce(into: [String: String]()) { fields, field in
            if let name = field.key as? String, let value = field.value as? String { fields[name] = value }
        }
        return HTTPCookie.cookies(withResponseHeaderFields: fields, for: url).map(SiteCookie.init)
    }

    /// 放进网页数据用的
    var httpCookie: HTTPCookie? {
        var properties: [HTTPCookiePropertyKey: Any] = [.name: name, .value: value, .domain: domain, .path: path]
        if let expires { properties[.expires] = expires }
        if secure { properties[.secure] = "TRUE" }
        if httpOnly { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
        return HTTPCookie(properties: properties)
    }

    /// 同一个 Cookie：名字、域名、路径都一样
    var key: [String] { [name, domain, path] }

    /// 是站点的 Cookie
    var isSite: Bool { sent(to: NodeSeek.host) }

    func expired(at now: Date) -> Bool {
        expires.map { $0 <= now } ?? false
    }

    /// 要不要带给 url：没过期、域名对得上、路径是它的前缀、https 才带的只带给 https（RFC 6265）
    func matches(_ url: URL, at now: Date) -> Bool {
        guard let host = url.host(), sent(to: host), !expired(at: now) else { return false }
        if secure, url.scheme != "https" { return false }
        let requestPath = url.path().isEmpty ? "/" : url.path()
        return requestPath == path || requestPath.hasPrefix(path.hasSuffix("/") ? path : path + "/")
    }

    private func sent(to host: String) -> Bool {
        let host = host.lowercased()
        guard domain.hasPrefix(".") else { return host == domain }
        return host == String(domain.dropFirst()) || host.hasSuffix(domain)
    }
}

extension [SiteCookie] {
    /// 发往 url 的请求要带的 Cookie 头，没有时为 nil；路径长的排在前面
    func header(for url: URL, at now: Date) -> String? {
        let sent = filter { $0.matches(url, at: now) }.sorted { $0.path.count > $1.path.count }
        return sent.isEmpty ? nil : sent.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }

    /// 收下 received：同一个 Cookie 换成新的，过期的去掉
    func receiving(_ received: [SiteCookie], at now: Date) -> [SiteCookie] {
        let keys = Set(received.map(\.key))
        return (filter { !keys.contains($0.key) } + received).filter { !$0.expired(at: now) }
    }

    /// 网页里的 Cookie 从 before 变成 after：新加的和值变了的收下，网页里删掉的这里也删掉；只有有效期不同的不算变了
    func applying(from before: [SiteCookie], to after: [SiteCookie], at now: Date) -> [SiteCookie] {
        let removed = Set(before.map(\.key)).subtracting(after.map(\.key))
        let values = Dictionary(before.map { ($0.key, $0.value) }) { first, _ in first }
        let changed = after.filter { values[$0.key] != $0.value }
        return filter { !removed.contains($0.key) }.receiving(changed, at: now)
    }
}

/// 一个访问收发 Cookie 的地方：账号的存在账号记录里（`AccountCookies`），一次登录这类事只在内存里（`MemoryCookies`）
protocol CookieStorage: AnyObject {
    var cookies: [SiteCookie] { get }
    func update(_ change: ([SiteCookie]) -> [SiteCookie])
}

extension CookieStorage {
    /// 发往 url 的请求要带的 Cookie 头，没有时为 nil
    func header(for url: URL) -> String? {
        cookies.header(for: url, at: .now)
    }

    /// 收下回复里给 url 的 Cookie
    func save(from response: HTTPURLResponse, for url: URL) {
        let received = SiteCookie.received(response, for: url)
        if !received.isEmpty { update { $0.receiving(received, at: .now) } }
    }
}

/// 一个身份的 Cookie，存在账号记录里：owner 是账号的 uid，nil 是没登录时的。只收站点的；这个账号已经不在手机上时不写
final class AccountCookies: CookieStorage {
    private let owner: Int?
    private let sessionStore: SessionStore

    init(owner: Int?, sessionStore: SessionStore) {
        self.owner = owner
        self.sessionStore = sessionStore
    }

    var cookies: [SiteCookie] { sessionStore.cookies(of: owner) }

    func update(_ change: ([SiteCookie]) -> [SiteCookie]) {
        sessionStore.updateCookies(of: owner) { change($0).filter(\.isSite) }
    }
}

/// 只在内存里的 Cookie
final class MemoryCookies: CookieStorage {
    private(set) var cookies: [SiteCookie]

    init(_ cookies: [SiteCookie] = []) {
        self.cookies = cookies
    }

    func update(_ change: ([SiteCookie]) -> [SiteCookie]) {
        cookies = change(cookies)
    }
}

/// 存在本机的格式（规矩见 `LocalData`）
extension SiteCookie {
    private enum CodingKeys: String, CodingKey {
        case name = "name", value = "value", domain = "domain", path = "path", expires = "expires", secure = "secure", httpOnly = "httpOnly"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        value = try c.decode(String.self, forKey: .value)
        domain = try c.decode(String.self, forKey: .domain)
        path = try c.decode(String.self, forKey: .path)
        expires = try c.decodeIfPresent(Date.self, forKey: .expires)
        secure = try c.decode(Bool.self, forKey: .secure)
        httpOnly = try c.decode(Bool.self, forKey: .httpOnly)
    }
}
