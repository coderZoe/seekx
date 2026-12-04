import Foundation

/// 站点拒绝了这次操作，message 是站点的原话，站点没给时是网页这时的说法
public class SiteRefusal: Error, @unchecked Sendable, CustomStringConvertible {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }

    public var description: String { message }
}

/// 回复读不懂：不是该有的 JSON 或页面，或者缺了该有的内容，给用户看的说法由数据层定
public struct UnreadableReply: Error, Sendable {
    public init() {}
}

/// 站点的响应：接口是否接受了这次请求，是不是 Cloudflare 的验证页，是不是被限速拒绝
enum Responses {
    /// Cloudflare 拦下请求时的响应头、状态码和页面标题
    private static let challengeMitigated = "challenge"
    private static let challengeCodes: Set<Int> = [403, 503]
    private static let challengeTitle = "<title>Just a moment...</title>"

    /// 请求太快时源站的 nginx 直接返回的状态码，站点程序没收到这个请求
    private static let rateLimited = 503

    /// 站点拦下请求时 Cloudflare 把它跳去的提醒页（2026-11-26 核对），页面标题是"提醒，禁止扫描"，f 带着被拦下的地址
    private static let scanWarningPage = "https://warning.nodeseek.com/scan"
    private static let blockedParam = "?f="
    static let scanWarning = "禁止扫描"

    /// 读取接口的响应，站点拒绝时抛出 [SiteRefusal]，原因用站点的原话，站点没给时用 refused
    @discardableResult
    static func accepted(_ text: String, refused: String = "操作失败") throws -> JSONObject {
        guard let json = JSONObject(text: text) else { throw UnreadableReply() }
        if json.bool("success") != true { throw SiteRefusal(json.text("message") ?? refused) }
        return json
    }

    /// 站点不接受时回复里说的原因，回复不是这样的 JSON 时为 nil
    static func refusal(_ text: String) -> SiteRefusal? {
        guard let json = JSONObject(text: text), json.bool("success") != true else { return nil }
        return json.text("message").map(SiteRefusal.init)
    }

    static func isChallenge(status: Int, body: String, cfMitigated: String?) -> Bool {
        cfMitigated == challengeMitigated || (challengeCodes.contains(status) && body.contains(challengeTitle))
    }

    /// 先排除了 Cloudflare 验证页之后，这个状态码表示请求太快、被站点拒绝
    static func isRateLimited(_ status: Int) -> Bool { status == rateLimited }

    /// url 是禁止扫描的提醒页时返回被拦下的地址，提醒页的 f 后面原样带着它（不编码，里面可能还有 ? 和 &），没带时为空；不是提醒页时为 nil
    static func scanBlocked(_ url: String?) -> String? {
        guard let url, url.hasPrefix(scanWarningPage) else { return nil }
        return url.range(of: blockedParam).map { String(url[$0.upperBound...]) } ?? ""
    }
}
