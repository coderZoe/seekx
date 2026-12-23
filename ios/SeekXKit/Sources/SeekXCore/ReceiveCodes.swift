import Foundation

/// 正文里的一个收款码：收款人、编号（Ref ID）、备注、每次付多少星辰、是不是一次性的
public struct ReceiveCode: Hashable, Sendable {
    public let memberId: Int
    public let refId: Int
    public let description: String
    public let amount: Int
    public let onetime: Bool
}

/// 一个收款码收到的付款：count 是付款记录的条数，stardust 是收到的星辰加起来
public struct ReceivedPayments: Hashable, Sendable {
    public let count: Int
    public let stardust: Int
}

/// 收款码卡片下面写的付款情况：收到的付款，和我付过没有；照网页分开查，哪一项没查到时为 nil
public struct ReceiveStats: Hashable, Sendable {
    public let received: ReceivedPayments?
    public let paid: Bool?

    public init(received: ReceivedPayments?, paid: Bool?) {
        self.received = received
        self.paid = paid
    }
}

/// 收款码的规则，和网页的收款码脚本一致：正文里的写法、生成时的默认值、付款情况怎么查
enum ReceiveCodes {
    private static let type = "stardust-receive"
    private static let listPath = "/api/stardust/list"

    /// 网页认的 nsapp 链接：类型只有小写字母、数字和横线，后面是不带空白的参数
    private static let linkPattern = UTF16Regex("^nsapp://([-a-z0-9]+)(\\?\\S+)$")
    private static let digits = UTF16Regex("^\\d+$")

    /// 网页生成收款码时 Ref ID 的默认值：100 加上一个小于一亿的随机数
    private static let refIdBase = 100
    private static let refIdSpan = 100_000_000

    /// 网页生成收款码时备注的默认值
    static let defaultDescription = "Pay with Stardust"

    /// 正文里收款码链接（`data-href`）的内容，不是收款码时为 nil，照网页：收款人、编号、数额都要是数字，备注取出后再解码一次，没有备注时是 "null"
    static func parse(_ href: String) -> ReceiveCode? {
        guard let match = linkPattern.wholeMatch(in: href), match.group(1) == type,
              let params = queryParams(String((match.group(2) ?? "").dropFirst())) else { return nil }
        func number(_ key: String) -> Int? { params[key].flatMap(Self.number) }
        guard let memberId = number("member_id"), let refId = number("ref_id"), let amount = number("diff") else { return nil }
        let description: String
        if let raw = params["description"] {
            // 网页用 decodeURIComponent：+ 照原样，写错时不显示这张卡片
            guard let decoded = raw.removingPercentEncoding else { return nil }
            description = decoded
        } else {
            description = "null"
        }
        return ReceiveCode(memberId: memberId, refId: refId, description: description, amount: amount, onetime: params["onetime"] == "true")
    }

    /// 生成页填的数额和 Ref ID 能生成的收款码：都要是正文里认得出的数字，不是时为 nil
    static func snippet(memberId: Int, refId: String, description: String, amount: String, onetime: Bool) -> String? {
        guard let ref = number(refId), let diff = number(amount) else { return nil }
        // 参数的顺序和编码和网页一样
        let params = [("member_id", String(memberId)), ("ref_id", String(ref)), ("description", description), ("diff", String(diff)), ("onetime", String(onetime))]
        return " nsapp://\(type)?" + params.map { "\($0)=\(componentEncoded($1))" }.joined(separator: "&") + " "
    }

    /// 生成收款码时 Ref ID 的默认值
    static func newRefId() -> Int { refIdBase + Int.random(in: 0..<refIdSpan) }

    /// 这个收款码的所有付款记录
    static func paymentsUrl(_ code: ReceiveCode) -> SiteAddress {
        siteApi("\(listPath)?member_id=\(code.memberId)&ref_id=\(code.refId)", signed: true)
    }

    /// 这个收款码里 me 付的记录，有记录就是付过
    static func myPaymentsUrl(_ code: ReceiveCode, me: Int) -> SiteAddress {
        siteApi("\(listPath)?member_id=\(code.memberId)&ref_id=\(code.refId)&peer_id=\(me)", signed: true)
    }

    /// 付款记录的条数和收到的星辰，只加正数，和网页一样
    static func received(_ text: String) throws -> ReceivedPayments {
        let records = try Responses.accepted(text).objects("records")
        return ReceivedPayments(count: records.count, stardust: records.compactMap { $0.int("diff") }.filter { $0 > 0 }.reduce(0, +))
    }

    /// 我在这个收款码里有没有付款记录
    static func paid(_ text: String) throws -> Bool { try !Responses.accepted(text).objects("records").isEmpty }

    /// 收款码里的数字：只有数字、放得进 64 位整数
    private static func number(_ text: String) -> Int? { digits.wholeMatch(in: text) == nil ? nil : Int(text) }

    /// 网页的 URLSearchParams：按 & 和 = 拆开，+ 当空格，同名的取第一个；写错时为 nil
    private static func queryParams(_ query: String) -> [String: String]? {
        var params: [String: String] = [:]
        for pair in query.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard let key = String(parts[0]).formURLDecoded, let value = String(parts.count > 1 ? parts[1] : "").formURLDecoded else { return nil }
            if params[key] == nil { params[key] = value }
        }
        return params
    }

    /// 网页的 encodeURIComponent：字母数字和 -_.!~*'() 不编码，空格编成 %20
    private static func componentEncoded(_ text: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.!~*'()")
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text
    }
}
