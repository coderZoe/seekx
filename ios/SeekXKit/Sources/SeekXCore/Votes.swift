import Foundation

/// 帖子里的一个投票。voted 表示我投过了，这时站点才给每项的票数
public struct VoteInfo: Hashable, Sendable {
    public let id: Int
    public let title: String
    public let multiple: Bool
    public let isPublic: Bool
    public let locked: Bool
    public let options: [VoteOption]

    public var voted: Bool { options.contains(where: \.chosen) }

    public var totalVotes: Int { options.reduce(0) { $0 + ($1.count ?? 0) } }
}

/// count 只在投过之后才有；voters 是公开投票里投了这一项的人，只有前几位
public struct VoteOption: Hashable, Sendable {
    public let id: Int
    public let text: String
    public let chosen: Bool
    public let count: Int?
    public let voters: [Int]
}

/// 投票的规则，和网页的投票脚本一致。投票接口都要带请求签名
enum Votes {
    /// 创建前网页弹出的确认：标题、说明、取消和确定按钮上的字
    static let createConfirm = Confirmation(title: "确认创建投票？", message: "创建后不可修改", cancel: "不同意", confirm: "同意")

    private static let infoPath = "/api/vote/info"
    private static let castPath = "/api/vote/voteforitem"
    private static let linkPrefix = "nsapp://vote?id="
    private static let linkPattern = UTF16Regex("^" + NSRegularExpression.escapedPattern(for: linkPrefix) + "(\\d+)$")

    /// 网页点"生成投票"时的检查：标题不能是空白，选项不能有空白的
    static func problem(title: String, options: [String]) -> String? {
        if title.isBlank { return "标题不可以为空白" }
        if options.contains(where: \.isBlank) { return "不可以有空白选项" }
        return nil
    }

    static func infoUrl(_ id: Int) -> SiteAddress { siteApi("\(infoPath)/\(id)", signed: true) }

    /// 正文里投票链接对应的投票编号，不是投票链接时为 nil
    static func linkId(_ href: String) -> Int? { linkPattern.wholeMatch(in: href)?.group(1).flatMap { Int($0) } }

    /// 投票的链接，正文里就是这样写的
    static func link(_ id: Int) -> String { linkPrefix + String(id) }

    /// 投票插入正文的写法，两边带空格
    static func snippet(_ id: Int) -> String { " \(link(id)) " }

    static func createRequest(title: String, multiple: Bool, isPublic: Bool, options: [String]) -> SiteRequest {
        SiteRequest(
            path: infoPath,
            body: Requests.json(["title": title, "multiple": multiple, "isPublic": isPublic, "items": options]),
            signed: true
        )
    }

    static func castRequest(_ optionIds: [Int]) -> SiteRequest {
        SiteRequest(path: castPath, body: Requests.json(["ids": optionIds]), signed: true)
    }

    static func parseInfo(_ text: String) throws -> VoteInfo {
        guard let vote = try Responses.accepted(text).object("vote"), let id = vote.int("id") else { throw UnreadableReply() }
        return VoteInfo(
            id: id,
            title: vote.string("title") ?? "",
            multiple: vote.bool("multiple") ?? false,
            isPublic: vote.bool("isPublic") ?? false,
            locked: vote.bool("locked") ?? false,
            options: vote.objects("items").compactMap { item in
                guard let optionId = item.int("vote_item_id") else { return nil }
                return VoteOption(
                    id: optionId,
                    text: item.string("text") ?? "",
                    chosen: item.bool("voted") ?? false,
                    count: item.int("count"),
                    voters: (item.array("voters") ?? []).compactMap { JSONValue.text($0).flatMap { Int($0) } }
                )
            }
        )
    }

    /// 创建成功后的投票编号
    static func parseCreated(_ text: String) throws -> Int {
        guard let id = try Responses.accepted(text).object("vote")?.int("id") else { throw UnreadableReply() }
        return id
    }
}
