import Foundation

/// 一个抽奖：抽哪个帖子、开奖时间（毫秒）、抽几个、从第几楼起、是否楼层去重
public struct LotteryDraw: Hashable, Sendable {
    public let postId: Int
    public let revealTime: Int
    public let count: Int
    public let start: Int
    public let removeDuplicated: Bool
}

/// 开奖时刻帖子里的一层：楼号、谁回的，站点没给名字时 name 为 nil
public struct LotteryFloor: Hashable, Sendable {
    public let floor: Int
    public let memberId: Int
    public let name: String?
}

/// 中奖名单里的一行：number 是有效的第几名；被跳过的重复楼层也列出来，number 为 nil
public struct LotteryEntry: Hashable, Sendable {
    public let floor: LotteryFloor
    public let number: Int?
}

/// 名单上方那句说的我中没中，text 是网页的原话
public enum LotteryOutcome: Hashable, Sendable {
    case won, lost, loggedOut

    public var text: String {
        switch self {
        case .won: "恭喜中奖🎁"
        case .lost: "谢谢参与😥"
        case .loggedOut: "登录后在抽奖贴下评论后参与抽奖"
        }
    }
}

/// 网页抽奖工具（/lucky，lucky.js）的规则：开奖链接、楼层名单、drand 随机数，以及打乱楼层取出中奖名单的算法，每一步都和网页一样
enum Lottery {
    private static let path = "/lucky"
    private static let floorsPath = "/api/content/floor-data"
    private static let linkPath = UTF16Regex("^\(path)\\?(.*)$")

    /// drand 的公开随机数：这条链从这个秒数开始，每 30 秒出一个数，第几轮就是开奖时刻落在第几个 30 秒
    private static let drandUrl = "https://api.drand.sh/8990e7a9aaed2ffed73dbd7092123d6f289930540d7651336225dc172e51b2ce/public/"
    private static let drandGenesisSeconds = 1595431050.0
    private static let drandPeriodSeconds = 30.0

    /// 开奖链接；网页链接里的 duplicate 和"楼层去重"相反，参数顺序和网页生成的一样
    static func link(_ draw: LotteryDraw) -> String {
        "\(NodeSeek.baseUrl)\(path)?post=\(draw.postId)&time=\(draw.revealTime)&count=\(draw.count)&start=\(draw.start)&duplicate=\(!draw.removeDuplicated)&mode=view"
    }

    /// 网页点"生成链接"时依次查的：主题帖ID、奖品数目、起始楼层，空着、不是数字都算没填，主题帖ID和奖品数目是 0 也算
    static func problem(post: String, count: String, start: String) -> String? {
        if postId(post) == nil { return "主题帖ID未指定" }
        if giftCount(count) == nil { return "奖品数目未指定" }
        if startFloor(start) == nil { return "起始楼层未指定" }
        return nil
    }

    /// 生成页填的字过了检查时的这次抽奖，revealTime 是开奖时间的毫秒数；没填好时为 nil（原因见 [problem]）
    static func draw(post: String, revealTime: Int, count: String, start: String, removeDuplicated: Bool) -> LotteryDraw? {
        guard let postId = postId(post), let gifts = giftCount(count), let first = startFloor(start) else { return nil }
        return LotteryDraw(postId: postId, revealTime: revealTime, count: gifts, start: first, removeDuplicated: removeDuplicated)
    }

    /// 开奖链接的 markdown 写法，插进正文的和网页"复制为markdown"复制的都是它
    static func snippet(_ draw: LotteryDraw) -> String { "[开奖链接](\(link(draw)))" }

    /// 照网页，开奖时间过了才开奖，now 是现在的毫秒数
    static func revealed(_ draw: LotteryDraw, now: Int) -> Bool { now > draw.revealTime }

    private static func postId(_ text: String) -> Int? { Int(text).flatMap { $0 == 0 ? nil : $0 } }

    private static func giftCount(_ text: String) -> Int? { Int32(text).flatMap { $0 == 0 ? nil : Int($0) } }

    private static func startFloor(_ text: String) -> Int? { Int32(text).map(Int.init) }

    /// 正文里的开奖链接（站点写成相对地址 /lucky?...，也可能是完整地址）。网页只在 mode=view 时开奖，别的链接不算
    static func parse(_ url: String) -> LotteryDraw? {
        guard let query = SiteLinks.path(url).flatMap({ linkPath.wholeMatch(in: $0)?.group(1) }) else { return nil }
        var params: [String: String] = [:]
        for pair in query.split(separator: "&", omittingEmptySubsequences: false) {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            if parts.count == 2 { params[String(parts[0])] = String(parts[1]) }
        }
        guard params["mode"] == "view",
              let postId = params["post"].flatMap({ Int($0) }),
              let revealTime = params["time"].flatMap({ Int($0) }),
              let count = params["count"].flatMap({ Int32($0) }),
              let start = params["start"].flatMap({ Int32($0) }) else { return nil }
        return LotteryDraw(postId: postId, revealTime: revealTime, count: Int(count), start: Int(start), removeDuplicated: params["duplicate"] == "false")
    }

    /// 开奖时刻这个帖子的楼层名单，看不到帖子时站点会拒绝
    static func floorsUrl(_ draw: LotteryDraw) -> SiteAddress { siteApi("\(floorsPath)?postId=\(draw.postId)&time=\(draw.revealTime)") }

    /// 楼层名单，站点拒绝时用它的原话，没给原因时照网页写"获取楼层信息失败"
    static func floors(_ text: String) throws -> [LotteryFloor] {
        try Responses.accepted(text, refused: "获取楼层信息失败").objects("data").compactMap { item in
            guard let floor = item.int("floor_id"), let memberId = item.int("member_id") else { return nil }
            return LotteryFloor(floor: floor, memberId: memberId, name: item.string("member_name"))
        }
    }

    /// 开奖时刻对应的那一轮 drand 随机数的地址
    static func randomnessUrl(_ draw: LotteryDraw) -> String {
        let round = Int(((Double(draw.revealTime) / 1000 - drandGenesisSeconds) / drandPeriodSeconds).rounded(.down))
        return drandUrl + String(round)
    }

    /// drand 回复里的随机数，一串十六进制字符
    static func randomness(_ text: String) throws -> String {
        guard let value = JSONObject(text: text)?.string("randomness"), !value.isEmpty else { throw UnreadableReply() }
        return value
    }

    /// 开奖，和网页一样：去重后用随机数打乱名单，依次取出够数的有效楼层，按楼号排好编号
    static func draw(_ draw: LotteryDraw, floors: [LotteryFloor], randomness: String) -> [LotteryEntry] {
        var seen = Set<Int>()
        let duplicate = floors.enumerated().map { index, floor in index >= draw.start && !seen.insert(floor.memberId).inserted }
        var taken: [(floor: LotteryFloor, counts: Bool)] = []
        var valid = 0
        for index in shuffledOrder(randomness, size: floors.count) {
            if valid >= draw.count { break }
            let floor = floors[index]
            if floor.floor < draw.start { continue }
            let counts = !(duplicate[index] && draw.removeDuplicated)
            if counts { valid += 1 }
            taken.append((floor, counts))
        }
        var sorted = taken.sorted { $0.floor.floor < $1.floor.floor }
        while let last = sorted.last, !last.counts { sorted.removeLast() }
        var number = 0
        return sorted.map { entry in
            if entry.counts { number += 1 }
            return LotteryEntry(floor: entry.floor, number: entry.counts ? number : nil)
        }
    }

    /// 我中没中：名单里有我有效的一层才算中，只有被跳过的重复楼层不算；没登录时 me 为 nil
    static func outcome(_ entries: [LotteryEntry], me: Int?) -> LotteryOutcome {
        guard let me else { return .loggedOut }
        return entries.contains { $0.floor.memberId == me && $0.number != nil } ? .won : .lost
    }

    /// 开奖时间（毫秒）按 zone 这个时区写成网页日期时间框的样子
    static func timeText(_ revealTime: Int, zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second],
                                            from: Date(timeIntervalSince1970: Double(revealTime) / 1000))
        return String(format: "%04d-%02d-%02d %02d:%02d:%02d", parts.year!, parts.month!, parts.day!, parts.hour!, parts.minute!, parts.second!)
    }

    /// 网页"生成@消息"拼出的那段：每个中奖的人 @名字 和他那一层的链接，最后一句恭喜；有中奖的人不知道名字时为 nil
    static func atMessage(postId: Int, entries: [LotteryEntry]) -> String? {
        let winners = entries.filter { $0.number != nil }
        guard winners.allSatisfy({ $0.floor.name != nil }) else { return nil }
        return winners.map { "@\($0.floor.name!) [#\($0.floor.floor)](\(Posts.floorPath(postId: postId, floor: $0.floor.floor))) " }.joined()
            + LotteryOutcome.won.text
    }

    /// 网页打乱楼层的办法：随机数用 cyrb128 算出四个种子交给 sfc32，按生成的数排出楼层的新顺序，整数运算照 JavaScript 的 32 位规则
    static func shuffledOrder(_ randomness: String, size: Int) -> [Int] {
        var random = SFC32(seed: cyrb128(randomness))
        return (0..<size).map { ($0, random.next()) }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    /// JavaScript 里逐个 charCodeAt 算的哈希，乘法是 Math.imul（32 位、溢出回绕）
    private static func cyrb128(_ text: String) -> [UInt32] {
        var h1: UInt32 = 1779033703
        var h2: UInt32 = 3144134277
        var h3: UInt32 = 1013904242
        var h4: UInt32 = 2773480762
        for unit in text.utf16 {
            let k = UInt32(unit)
            h1 = h2 ^ ((h1 ^ k) &* 597399067)
            h2 = h3 ^ ((h2 ^ k) &* 2869860233)
            h3 = h4 ^ ((h3 ^ k) &* 951274213)
            h4 = h1 ^ ((h4 ^ k) &* 2716044179)
        }
        h1 = (h3 ^ (h1 >> 18)) &* 597399067
        h2 = (h4 ^ (h2 >> 22)) &* 2869860233
        h3 = (h1 ^ (h3 >> 17)) &* 951274213
        h4 = (h2 ^ (h4 >> 19)) &* 2716044179
        return [h1 ^ h2 ^ h3 ^ h4, h2 ^ h1, h3 ^ h1, h4 ^ h1]
    }

    /// 网页用的小随机数发生器 sfc32，每次给出 0 到 1 之间的数
    private struct SFC32 {
        var a, b, c, d: UInt32

        init(seed: [UInt32]) {
            (a, b, c, d) = (seed[0], seed[1], seed[2], seed[3])
        }

        mutating func next() -> Double {
            var t = a &+ b
            a = b ^ (b >> 9)
            b = c &+ (c << 3)
            c = (c << 21) | (c >> 11)
            d &+= 1
            t &+= d
            c &+= t
            return Double(t) / 4294967296
        }
    }
}
