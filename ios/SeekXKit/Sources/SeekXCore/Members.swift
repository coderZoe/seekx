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
