import Foundation

/// 我的一个邀请码：码、用没用过、创建时间
public struct InviteCode: Hashable, Sendable {
    public let code: String
    public let used: Bool
    public let created: Date?
}

/// 买邀请码用鸡腿还是星辰；rawValue 是站点接口里的名字
public enum InvitePayment: String, Hashable, Sendable, CaseIterable {
    case coin, stardust
}

/// 我的邀请码和购买，和网页的邀请页一致
enum Invites {
    static let pricesUrl = siteApi("/api/invite/config")
    private static let buyPath = "/api/invite/buyOne"
    /// 网页的邀请码列表每页 50 个
    private static let perPage = 50

    static func listUrl(_ page: Int) -> SiteAddress { siteApi("/api/invite/list?page=\(page)") }

    /// 我的邀请码的第 page 页
    static func list(_ text: String, page: Int) throws -> ItemsPage<InviteCode, Int> {
        let json = try Responses.accepted(text)
        let codes = json.objects("data").compactMap { item in
            item.string("code").map { InviteCode(code: $0, used: item.truthy("applied"), created: item.date("created_at")) }
        }
        let total = json.int("total") ?? 0
        return numberedPage(codes, page: page, pages: (total + perPage - 1) / perPage)
    }

    /// 每种付法要多少，站点没开放的付法不在里面
    static func prices(_ text: String) throws -> [InvitePayment: Int] {
        guard let payment = try Responses.accepted(text).object("payment") else { return [:] }
        var prices: [InvitePayment: Int] = [:]
        for kind in InvitePayment.allCases {
            if let option = payment.object(kind.rawValue), let cost = option.int("cost"), option.truthy("enabled") {
                prices[kind] = cost
            }
        }
        return prices
    }

    static func buyRequest(_ payment: InvitePayment) -> SiteRequest {
        SiteRequest(
            path: buyPath,
            body: Requests.json(["payment": payment.rawValue]),
            headers: [Requests.challengeHeader: Requests.challengeToken],
            tokens: .csrf
        )
    }

    /// 买完剩下的鸡腿或星辰：回复里和付法同名的字段。站点拒绝时抛出 `SiteRefusal`
    static func bought(_ text: String, payment: InvitePayment) throws -> Int? { try Responses.accepted(text).int(payment.rawValue) }
}
