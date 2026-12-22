import Foundation

/// 一个用户的公开信息：coin 是鸡腿，posts、comments 是主题帖数和评论数，roles 是身份称号，followed 是我关注了没有，readme 是个人说明的 Markdown
public struct Member: Hashable, Sendable {
    public let uid: Int
    public let name: String?
    public let level: Int
    public let coin: Int
    public let stardust: Int
    public let bio: String?
    public let joinedAt: Date?
    public let posts: Int
    public let comments: Int
    public let follows: Int
    public let fans: Int
    public let roles: [Role]
    public let followed: Bool
    public let readme: String?
}

extension Member {
    /// 关注（followed 为 true）或取消关注以后的样子：粉丝数跟着加一或减一
    public func withFollowed(_ followed: Bool) -> Member {
        guard followed != self.followed else { return self }
        return Member(
            uid: uid, name: name, level: level, coin: coin, stardust: stardust, bio: bio, joinedAt: joinedAt, posts: posts, comments: comments,
            follows: follows, fans: fans + (followed ? 1 : -1), roles: roles, followed: followed, readme: readme
        )
    }
}

/// 名单里的一个人：找人、关注和粉丝列表只给这些，没有身份和个人说明，要看全的得取 `Member`
public struct MemberSummary: Hashable, Sendable {
    public let uid: Int
    public let name: String?
    public let level: Int
    public let posts: Int
    public let comments: Int
}

/// 用户主页列表里的一个帖子，主题帖和收藏都是它。站点只给标题和阅读权限，不给时间和摘要
public struct MemberPost: Hashable, Sendable {
    public let postId: Int
    public let title: String
    public let readLimit: ReadLimit?
}

/// 用户主页列表里的一条评论，floor 是 0 时就是主楼。text 是站点给的评论文字，没有文字时为空
public struct MemberComment: Hashable, Sendable {
    public let postId: Int
    public let title: String
    public let readLimit: ReadLimit?
    public let floor: Int
    public let text: String
}

/// 用户接口的解析：用户信息、主页上的列表、按名字找人、关注和粉丝
enum Members {
    private static let detail = "detail"
    private static let memberList = "memberList"
    private static let discussions = "discussions"
    private static let commentList = "comments"

    /// 网页把这些文字放进普通的 HTML 元素，连续的空白显示成一个空格，首尾的空白不显示
    private static let whitespace = UTF16Regex("[ \\t\\n\\x0B\\f\\r]+")
    private static let avatarPattern = UTF16Regex("^" + NSRegularExpression.escapedPattern(for: NodeSeek.baseUrl) + "/avatar/\\d+\\.png$")
    private static let spacePath = UTF16Regex("^/space/(\\d+)(?:[#?].*)?$")

    /// 我关注的人和关注我的人，站点只给登录的账号自己看，一次给出全部，没有分页
    static let followingUrl = siteApi("/api/fans/follow")
    static let followersUrl = siteApi("/api/fans/fans")

    /// 用户信息，带上个人说明页
    static func infoUrl(_ uid: Int) -> SiteAddress { siteApi("/api/account/getInfo/\(uid)?readme=1") }

    /// 只看等级时的用户信息，不带个人说明页，比 `infoUrl` 轻
    static func levelUrl(_ uid: Int) -> SiteAddress { siteApi("/api/account/getInfo/\(uid)") }

    /// 网页上 @名字 链到的地址：有这个名字（大小写一致）的用户时站点跳到他的主页，没有时返回 404
    static func byNameUrl(_ name: String) -> SiteAddress { sitePage("/member?t=\(pathEncoded(name))") }

    /// 用户的主题帖，一页一页往后取，取到空的一页就是没有了。评论也一样
    static func postsUrl(_ uid: Int, page: Int) -> SiteAddress { siteApi("/api/content/list-discussions?uid=\(uid)&page=\(page)") }

    static func commentsUrl(_ uid: Int, page: Int) -> SiteAddress { siteApi("/api/content/list-comments?uid=\(uid)&page=\(page)") }

    /// 按名字找人，名字里包含这段文字就算，不分大小写。要登录，和搜帖子共用 `NodeSeek.searchInterval` 的限速
    static func findUrl(_ name: String) -> SiteAddress { siteApi("/api/account/find/\(pathEncoded(name))") }

    /// 用户主页的网页地址
    static func spaceUrl(_ uid: Int) -> SiteAddress { sitePage("/space/\(uid)") }

    static func avatarUrl(_ uid: Int) -> String { "\(NodeSeek.baseUrl)/avatar/\(uid).png" }

    /// 是不是用户头像的地址
    static func isAvatarUrl(_ url: String) -> Bool { avatarPattern.wholeMatch(in: url) != nil }

    /// 用户主页地址（/space/uid）里的 uid，别的地址为 nil
    static func spaceLink(_ url: String) -> Int? {
        SiteLinks.path(url).flatMap { spacePath.wholeMatch(in: $0)?.group(1) }.flatMap { Int($0) }
    }

    /// 关注或取消关注一个用户
    static func followRequest(_ uid: Int, followed: Bool) -> SiteRequest {
        SiteRequest(path: followed ? "/api/fans/add" : "/api/fans/del", body: Requests.json(["followed_member_id": uid]))
    }

    static func member(_ text: String) throws -> Member {
        guard let member = try Responses.accepted(text).object(detail).flatMap(member) else { throw UnreadableReply() }
        return member
    }

    /// 用户信息里的等级
    static func level(_ text: String) throws -> Int {
        guard let level = try Responses.accepted(text).object(detail)?.int("rank") else { throw UnreadableReply() }
        return level
    }

    /// 一串用户：按名字找人的结果、我关注的人、关注我的人，都是这个格式
    static func list(_ text: String) throws -> [MemberSummary] { try Responses.accepted(text).objects(memberList).compactMap(summary).uniqued(by: \.uid) }

    static func posts(_ text: String, page: Int) throws -> ItemsPage<MemberPost, Int> {
        openEndedPage(try Responses.accepted(text).objects(discussions).compactMap(post), page: page)
    }

    static func comments(_ text: String, page: Int) throws -> ItemsPage<MemberComment, Int> {
        let comments = try Responses.accepted(text).objects(commentList).compactMap { json -> MemberComment? in
            guard let postId = json.int("post_id"), let floor = json.int("floor_id") else { return nil }
            return MemberComment(postId: postId, title: shown(json, "title"), readLimit: readLimit(json), floor: floor, text: shown(json, "text"))
        }
        return openEndedPage(comments, page: page)
    }

    static func post(_ json: JSONObject) -> MemberPost? {
        json.int("post_id").map { MemberPost(postId: $0, title: shown(json, "title"), readLimit: readLimit(json)) }
    }

    private static func member(_ json: JSONObject) -> Member? {
        guard let uid = json.int("member_id") else { return nil }
        return Member(
            uid: uid,
            name: json.string("member_name"),
            level: json.int("rank") ?? 0,
            coin: json.int("coin") ?? 0,
            stardust: json.int("stardust") ?? 0,
            bio: shown(json, "bio").nonEmpty,
            joinedAt: json.date("created_at"),
            posts: json.int("nPost") ?? 0,
            comments: json.int("nComment") ?? 0,
            follows: json.int("follows") ?? 0,
            fans: json.int("fans") ?? 0,
            roles: parseRoles(json.objects("roles")),
            followed: json.bool("followed") ?? false,
            readme: json.string("readme").flatMap { $0.isBlank ? nil : $0 }
        )
    }

    private static func summary(_ json: JSONObject) -> MemberSummary? {
        guard let uid = json.int("member_id") else { return nil }
        return MemberSummary(uid: uid, name: json.string("member_name"), level: json.int("rank") ?? 0,
                             posts: json.int("nPost") ?? 0, comments: json.int("nComment") ?? 0)
    }

    private static func readLimit(_ json: JSONObject) -> ReadLimit? { json.int("rank").flatMap(ReadLimit.of) }

    /// 按网页显示出来的样子取文字
    private static func shown(_ json: JSONObject, _ key: String) -> String {
        whitespace.replacing(in: (json.string(key) ?? "").trimmed, with: " ")
    }

    /// 放在地址路径里的名字：和表单编码一样，只是空格写成 %20
    private static func pathEncoded(_ text: String) -> String {
        text.formURLEncoded.replacingOccurrences(of: "+", with: "%20")
    }
}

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
