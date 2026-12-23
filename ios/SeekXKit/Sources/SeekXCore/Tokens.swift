import Foundation

/// 站点令牌：设备令牌（登录时带上，站点靠它认出是同一台设备）和 CSRF 令牌（买邀请码时带上），还没有的为 nil
public struct SiteTokens: Hashable, Sendable, Codable {
    public var security: String?
    public var csrf: String?

    public init(security: String? = nil, csrf: String? = nil) {
        self.security = security
        self.csrf = csrf
    }
}

/// 存在本机账号记录里的格式：每个字段在文件里的名字写死；后来加的字段读不到时用默认值
extension SiteTokens {
    private enum CodingKeys: String, CodingKey {
        case security = "security", csrf = "csrf"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        security = try c.decodeIfPresent(String.self, forKey: .security)
        csrf = try c.decodeIfPresent(String.self, forKey: .csrf)
    }
}

/// 写请求和站点令牌的关系，照网页
public enum TokenUse: Hashable, Sendable {
    case none
    /// 带上 CSRF 令牌：买邀请码
    case csrf
    /// 回复头里有新令牌就换上：改密码
    case renew
    /// 带上设备令牌，回复头里有新令牌就换上：登录（网页还带浏览器指纹 x-integrity-token，app 给不出，不带）
    case signIn
}

/// 站点网页存在本地的两种令牌，app 存在每个账号的记录里：登录、改密码的回复头里给新的，登录时带上设备令牌，买邀请码时带上 CSRF 令牌
enum Tokens {
    private static let securityHeader = "x-security-token"
    private static let csrfHeader = "x-csrf-token"
    /// 没有 CSRF 令牌时网页带的值
    private static let missing = "null"
    /// 网页把两种令牌原样存在本地存储的这两个名字下，每次用时才读（2026-12-18 读站点 tokens 模块核对）
    private static let securityKey = "security_token"
    private static let csrfKey = "csrf_token"

    /// 读出网页本地存储里的两种令牌，结果是 {security, csrf}，没有的为 null
    static let readScript = "({security: localStorage.getItem('\(securityKey)'), csrf: localStorage.getItem('\(csrfKey)')})"

    /// 网页开始加载时执行：是站点的网页时，本地存储里还没有的那种放进 tokens 里的，网页自己存过的不动；tokens 两种都没有时为 nil
    static func seedScript(_ tokens: SiteTokens) -> String? {
        let items = [(securityKey, tokens.security), (csrfKey, tokens.csrf)].compactMap { key, value in
            value.flatMap { value in (try? JSONEncoder().encode(value)).map { (key, String(decoding: $0, as: UTF8.self)) } }
        }
        guard !items.isEmpty else { return nil }
        let puts = items.map { key, literal in "if (localStorage.getItem('\(key)') === null) localStorage.setItem('\(key)', \(literal));" }.joined()
        return "if (location.origin === '\(NodeSeek.baseUrl)') { \(puts) }"
    }

    /// `readScript` 读出的结果（JSON），读不成时当作网页里没有令牌
    static func parse(_ json: String) -> SiteTokens {
        guard let read = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] else { return SiteTokens() }
        return SiteTokens(security: (read["security"] as? String)?.nonEmpty, csrf: (read["csrf"] as? String)?.nonEmpty)
    }

    static func headers(_ use: TokenUse, _ tokens: SiteTokens) -> [String: String] {
        switch use {
        case .csrf: [csrfHeader: tokens.csrf ?? missing]
        case .signIn: tokens.security.map { [securityHeader: $0] } ?? [:]
        case .none, .renew: [:]
        }
    }

    /// 收到回复之后的令牌：回复头里给了新的就换上，没给的照旧；不用换令牌的请求，或者回复里一个也没给时为 nil
    static func renewed(_ use: TokenUse, _ tokens: SiteTokens, header: (String) -> String?) -> SiteTokens? {
        guard use == .renew || use == .signIn else { return nil }
        let security = header(securityHeader)?.nonEmpty
        let csrf = header(csrfHeader)?.nonEmpty
        guard security != nil || csrf != nil else { return nil }
        return SiteTokens(security: security ?? tokens.security, csrf: csrf ?? tokens.csrf)
    }
}
