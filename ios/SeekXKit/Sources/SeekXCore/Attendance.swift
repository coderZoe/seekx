import Foundation

/// 签到的两种：固定 5 个鸡腿；试试手气，鸡腿数随机
public enum CheckInKind: Hashable, Sendable {
    case fixed, random
}

/// 今天的免费投喂：用了几次，每天几次
public struct FreeLikes: Hashable, Sendable {
    public let used: Int
    public let max: Int

    /// 还有免费的次数
    public var left: Bool { max > used }
}

/// 今天的进度，和网页的进度页、签到页一致：checkIn 是今天签到得的鸡腿，还没签时为 nil；发帖和评论是今天已经得的鸡腿和上限
public struct TodayProgress: Hashable, Sendable {
    public let checkIn: Int?
    public let postCoins: Int
    public let maxPostCoins: Int
    public let commentCoins: Int
    public let maxCommentCoins: Int
    public let freeLikes: FreeLikes
}

/// 签到的结果
public enum CheckInResult: Hashable, Sendable {
    /// 签上了：站点的原话，和签到后的鸡腿数
    case done(message: String, coin: Int?)
    /// 站点不让签，reason 是站点的原话
    case refused(reason: String)
}

/// 今天签到排行榜的一页，按名次排：myGain 是我今天签到得的鸡腿、myOrder 是我的名次，没签或没登录时为 nil
public struct CheckInBoard: Paged, Hashable, Sendable {
    public let myGain: Int?
    public let myOrder: Int?
    public let items: [CheckInEntry]
    public let next: Int?
}

/// 排行榜上的一个人：签到得了几个鸡腿，站点没给名字时 name 为 nil
public struct CheckInEntry: Hashable, Sendable {
    public let uid: Int
    public let name: String?
    public let gain: Int
}

/// 签到，和网页排行榜页（/board）一致：两个按钮、排行榜、页上的字
enum Attendance {
    static let progressUrl = siteApi("/api/progress/today")
    /// 网页投喂鸡腿前查免费次数用的，回复里只有免费投喂那两项
    static let freeLikeUrl = siteApi("/api/progress/today?scope=freelike")
    private static let checkInPath = "/api/attendance"
    /// 排行榜一页的人数，和站点一样
    private static let boardPageSize = 50
    /// 网页进度页按每帖 5 个鸡腿算发帖得的鸡腿，评论按每条 1 个
    private static let coinsPerPost = 5

    static let unsigned = "今日还未签到"
    static let boardTitle = "今日签到鸡腿排行榜"

    static func boardUrl(_ page: Int) -> SiteAddress { siteApi("/api/attendance/board?page=\(page)") }

    /// 签过以后网页排行榜页最上面那句
    static func signedText(gain: Int, order: Int) -> String { "今日签到获得鸡腿\(gain)个，当前排名第\(order)" }

    /// 网页排行榜页上两个按钮的字
    static func kindText(_ kind: CheckInKind) -> String {
        switch kind {
        case .fixed: "鸡腿 x 5"
        case .random: "试试手气"
        }
    }

    /// 排行榜的第 page 页
    static func board(_ text: String, page: Int) throws -> CheckInBoard {
        guard let json = JSONObject(text: text) else { throw UnreadableReply() }
        let record = json.object("record")
        let entries = json.objects("list").compactMap { entry in
            entry.int("member_id").map { CheckInEntry(uid: $0, name: entry.string("member_name"), gain: entry.int("gain") ?? 0) }
        }
        let total = json.int("total") ?? entries.count
        let next = !entries.isEmpty && page * boardPageSize < total ? page + 1 : nil
        return CheckInBoard(myGain: record?.int("gain"), myOrder: record == nil ? nil : json.int("order"), items: entries, next: next)
    }

    /// progress 是今日进度，没登录时站点拒绝；board 是签到排行榜第 1 页，里面有自己今天的签到
    static func today(progress: String, board: CheckInBoard) throws -> TodayProgress {
        let bonus = try Responses.accepted(progress)
        return TodayProgress(
            checkIn: board.myGain,
            postCoins: (bonus.int("postBonusCount") ?? 0) * coinsPerPost,
            maxPostCoins: (bonus.int("maxPostBonusCount") ?? 0) * coinsPerPost,
            commentCoins: bonus.int("commentBonusCount") ?? 0,
            maxCommentCoins: bonus.int("maxCommentBonusCount") ?? 0,
            freeLikes: freeLikes(bonus)
        )
    }

    /// 投喂鸡腿前查的免费次数
    static func freeLikes(_ text: String) throws -> FreeLikes { freeLikes(try Responses.accepted(text)) }

    private static func freeLikes(_ json: JSONObject) -> FreeLikes {
        FreeLikes(used: json.int("freeLikeUsed") ?? 0, max: json.int("maxFreeLike") ?? 0)
    }

    static func checkInRequest(_ kind: CheckInKind) -> SiteRequest {
        SiteRequest(path: "\(checkInPath)?random=\(kind == .random)", body: nil)
    }

    static func checkIn(_ text: String) throws -> CheckInResult {
        if let refusal = Responses.refusal(text) { return .refused(reason: refusal.message) }
        let json = try Responses.accepted(text)
        return .done(message: json.string("message") ?? "", coin: json.int("current"))
    }
}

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

    /// 买完剩下的鸡腿或星辰：回复里和付法同名的字段。站点拒绝时抛出 [SiteRefusal]
    static func bought(_ text: String, payment: InvitePayment) throws -> Int? { try Responses.accepted(text).int(payment.rawValue) }
}
