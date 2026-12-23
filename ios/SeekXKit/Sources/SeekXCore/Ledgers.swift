import Foundation

/// 鸡腿流水的一条：变动、变动后的余额、站点写的原因（原样显示）、时间
public struct CoinRecord: Hashable, Sendable {
    public let change: Int
    public let balance: Int
    public let reason: String
    public let time: Date?
}

/// 星辰流水的类型，名字和网页一致；rawValue 是站点给的类型
public enum StardustKind: String, Hashable, Sendable {
    case system, admin, transfer, upvote, buyCode

    public var label: String {
        switch self {
        case .system: "系统"
        case .admin: "管理"
        case .transfer: "转账"
        case .upvote: "点赞"
        case .buyCode: "购买邀请码"
        }
    }
}

/// 星辰流水的一条：peer 是对方的 uid，kind 为 nil 时是网页也不认识的类型，typeName 是显示的类型名，change 为负是转出
public struct StardustRecord: Hashable, Sendable {
    public let id: Int
    public let peer: Int?
    public let kind: StardustKind?
    public let typeName: String
    public let change: Int
    public let balance: Int
    public let time: Date?
}

/// 鸡腿流水和星辰流水，和网页的账簿页、星辰记录页一致
enum Ledgers {
    /// 鸡腿流水每页的条数
    private static let coinsPerPage = 20
    /// 网页的账簿页最多翻到第 100 页
    private static let maxCoinPages = 100
    /// 网页的星辰记录页每次取 10 条
    private static let stardustPerPage = 10

    static func coinsUrl(_ page: Int) -> SiteAddress { siteApi("/api/account/credit/page-\(page)") }

    /// 第 page 页，每行是 [变动, 余额, 原因, …, 时间]，时间总在最后，和网页取法一致
    static func coins(_ text: String, page: Int) throws -> ItemsPage<CoinRecord, Int> {
        let json = try Responses.accepted(text)
        let records = (json.array("data") ?? []).compactMap { $0 as? [Any] }.compactMap { row -> CoinRecord? in
            guard let change = JSONValue.int(row[safe: 0]), let balance = JSONValue.int(row[safe: 1]) else { return nil }
            return CoinRecord(change: change, balance: balance, reason: row[safe: 2] as? String ?? "", time: (row.last as? String).flatMap(parseSiteDate))
        }
        let total = json.int("total") ?? 0
        return numberedPage(records, page: page, pages: min(maxCoinPages, (total + coinsPerPage - 1) / coinsPerPage))
    }

    /// uid 的星辰流水，before 是上一页给的游标，第一页为 nil
    static func stardustUrl(_ uid: Int, before: Int?) -> SiteAddress {
        siteApi("/api/stardust/list?count=\(stardustPerPage)&member_id=\(uid)" + (before.map { "&before_id=\($0)" } ?? ""))
    }

    /// 下一页要带的游标是这一页的 cursor
    static func stardust(_ text: String) throws -> ItemsPage<StardustRecord, Int> {
        let json = try Responses.accepted(text)
        let records = json.objects("records").compactMap { item -> StardustRecord? in
            guard let id = item.int("id"), let change = item.int("diff") else { return nil }
            let type = item.string("type") ?? ""
            let kind = StardustKind(rawValue: type)
            return StardustRecord(
                id: id,
                peer: item.int("peer_id").flatMap { $0 > 0 ? $0 : nil },
                kind: kind,
                typeName: kind?.label ?? type,
                change: change,
                balance: item.int("result") ?? 0,
                time: item.date("created_at")
            )
        }
        return ItemsPage(items: records, next: json.bool("exist_more") == true ? json.int("cursor") : nil)
    }
}
