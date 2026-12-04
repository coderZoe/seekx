import CryptoKit
import Foundation

/// 一次写操作，由 app 直接 POST 给站点：body 是 JSON 内容，form 是表单上传（换头像），headers 是站点网页给这个接口另加的请求头，
/// signed 是要带请求签名，tokens 是它和站点令牌的关系
public struct SiteRequest: Hashable, Sendable {
    public let path: String
    public let body: String?
    public let headers: [String: String]
    public let signed: Bool
    public let form: SiteForm?
    public let tokens: TokenUse

    init(path: String, body: String?, headers: [String: String] = [:], signed: Bool = false, form: SiteForm? = nil, tokens: TokenUse = .none) {
        precondition(form == nil || body == nil, "表单上传没有 JSON 内容")
        self.path = path
        self.body = body
        self.headers = headers
        self.signed = signed
        self.form = form
        self.tokens = tokens
    }
}

/// 表单上传的内容：按顺序的几个普通字段，最后一个文件
public struct SiteForm: Hashable, Sendable {
    public let fields: [Field]
    public let file: SiteFile

    public struct Field: Hashable, Sendable {
        public let name: String
        public let value: String
    }
}

/// 表单里的文件：字段名、文件名、类型和内容
public struct SiteFile: Hashable, Sendable {
    public let field: String
    public let name: String
    public let type: String
    public let bytes: Data
}

/// 各种写操作共用的：网页发请求时带的请求头、请求签名、固定的请求头、请求内容的写法
enum Requests {
    /// JSON 内容的类型，和站点网页写的一样不带字符集
    static let jsonType = "application/json"

    /// 站点网页用 fetch 发写请求时浏览器自己带上的请求头，app 照带：从站点首页发出的同源请求。
    /// 站点只接受 Origin 正是自己地址的写请求，其余一律回 high risk action
    static let pageHeaders: [String: String] = [
        "Accept": "*/*",
        "Origin": NodeSeek.baseUrl,
        "Referer": "\(NodeSeek.baseUrl)/",
        "Sec-Fetch-Site": "same-origin",
        "Sec-Fetch-Mode": "cors",
        "Sec-Fetch-Dest": "empty",
    ]

    /// 站点接口的请求签名放在这个请求头里，投票和转账要带
    static let signHeader = "x-dynamic-sign"

    /// 退出登录和买邀请码时网页带的固定请求头
    static let challengeHeader = "x-csrf-challenge"
    static let challengeToken = "simple-token"

    /// 表态、收藏这些接口里 action 的两种值
    static let add = "add"
    static let remove = "remove"

    /// 网页的请求签名：请求方法、完整地址、浏览器标识、请求内容用两个换行连起来，取 SHA-1 的十六进制
    static func sign(method: String, url: String, userAgent: String, body: String) -> String {
        let digest = Insecure.SHA1.hash(data: Data([method, url, userAgent, body].joined(separator: "\n\n").utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// 请求的 JSON 内容，键按写的顺序
    static func json(_ fields: KeyValuePairs<String, Any?>) -> String { JSONWriter.object(fields) }
}
