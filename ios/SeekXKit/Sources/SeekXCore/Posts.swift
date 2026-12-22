import Foundation

/// 帖子的网页：首页和分区的列表、推荐阅读、搜索、帖子的一页，以及楼层在哪一页，和网页一致
enum Posts {
    /// 一页的楼层数，第 1 页另外多一层楼主（0 到 10 楼）
    private static let floorsPerPage = 10
    private static let pathPattern = UTF16Regex("^/post-(\\d+)-\\d+(?:\\?[^#]*)?(?:#(\\d+))?$")

    static func listUrl(category: String?, page: Int, sort: Sort) -> SiteAddress {
        let path = category.map { "/categories/\($0)/page-\(page)" } ?? "/page-\(page)"
        return sitePage("\(path)?sortBy=\(sort.param)")
    }

    /// 推荐阅读（站点的精品帖）的一页，和网页的 /award 一样能按新评论、新帖子排
    static func awardUrl(page: Int, sort: Sort) -> SiteAddress { sitePage("/award/page-\(page)?sortBy=\(sort.param)") }

    /// 搜索结果的一页，category 为 nil 时搜全部分区，和网页搜索框搜出来翻页的地址一样
    static func searchUrl(query: String, category: String?, page: Int) -> SiteAddress {
        let within = category.map { "&category=\($0.formURLEncoded)" } ?? ""
        return sitePage("/search?q=\(query.formURLEncoded)\(within)&page=\(page)")
    }

    /// 搜帖子能选的分区，和网页搜索框里的一样：页面配置里在首页"全部"里显示的那些
    static func searchCategories(_ all: [Category]) -> [Category] { all.filter(\.inHome) }

    static func pageUrl(postId: Int, page: Int) -> SiteAddress { sitePage("/post-\(postId)-\(page)") }

    static func pageOfFloor(_ floor: Int) -> Int { max(floor - 1, 0) / floorsPerPage + 1 }

    static func lastFloorOfPage(_ page: Int) -> Int { page * floorsPerPage }

    /// 帖子某一层的站内路径，和网页的楼层链接一样指向那一层所在的页
    static func floorPath(postId: Int, floor: Int) -> String { "/post-\(postId)-\(pageOfFloor(floor))#\(floor)" }

    /// 指向帖子的站内地址，别的地址为 nil
    static func link(_ url: String) -> (postId: Int, floor: Int?)? {
        guard let path = SiteLinks.path(url), let match = pathPattern.wholeMatch(in: path), let postId = match.group(1).flatMap({ Int($0) }) else {
            return nil
        }
        return (postId, match.group(2).flatMap { Int($0) })
    }
}

/// 解析帖子列表 HTML，首页、分区、搜索是同一种结构
enum PostListParser {
    /// 第 page 页，网页显示着的翻页栏里有"下一页"时才有下一页；网页搜不到时把翻页栏藏起来，里面照样有"下一页"
    static func parse(_ html: String, page: Int) -> PostListPage {
        guard let doc = Html.parse(html) else { return PostListPage(items: [], next: nil, rotating: []) }
        let hasNext = doc.all(".nsk-pager").contains { shown($0) && $0.first("a[rel=next]") != nil }
        return PostListPage(
            items: doc.all("ul.post-list > li.post-list-item").compactMap(parseItem),
            next: hasNext ? page + 1 : nil,
            rotating: PageConfig.read(html).map(rotating) ?? []
        )
    }

    /// 网页没把它藏起来（网页用 display:none 藏）
    private static func shown(_ element: HtmlElement) -> Bool {
        !element.attribute("style").replacingOccurrences(of: " ", with: "").contains("display:none")
    }

    /// 列表里的一条，连同标题后面的置顶、精品、只读、阅读等级标记
    private static func parseItem(_ item: HtmlElement) -> PostSummary? {
        guard let link = item.first(".post-title a[href]"), let id = Posts.link(link.attribute("href"))?.postId else { return nil }
        let author = item.first(".info-author a")
        let title = item.first(".post-title")
        return PostSummary(
            id: id,
            title: link.plainText.trimmed,
            authorName: author?.plainText.trimmed.nonEmpty,
            authorUid: (item.first("img[data-uid]")?.attribute("data-uid")).flatMap { Int($0) }
                ?? author.flatMap { Members.spaceLink($0.attribute("href")) },
            views: (item.first(".info-views span")?.plainText.trimmed).flatMap { Int($0) },
            comments: (item.first(".info-comments-count span")?.plainText.trimmed).flatMap { Int($0) },
            lastActive: item.first(".info-last-comment-time time[datetime]").flatMap { parseSiteDate($0.attribute("datetime")) },
            categoryName: item.first(".post-info a[href^=/categories/]")?.plainText.trimmed,
            pinned: title?.first(".pined, [title=置顶]") != nil,
            award: title?.first("a[href=\"/award\"]") != nil,
            locked: title?.first(".nsk-badge.read-only") != nil,
            readLimit: (title?.first("use[href=\"#lock\"]")?.closest("span")?.plainText.trimmed).flatMap { Int($0) }.flatMap(ReadLimit.of)
        )
    }

    /// 页面内嵌数据里的轮播置顶帖，网页把它们放在列表上面轮流显示
    private static func rotating(_ config: JSONObject) -> [PostSummary] {
        (config.array("rotateTopics") ?? []).compactMap { item in
            guard let topic = (item as? [String: Any]).map(JSONObject.init),
                  let id = topic.int("postId"),
                  let title = topic.string("titleText")?.trimmed else { return nil }
            let op = topic.object("op")
            return PostSummary(
                id: id,
                title: title,
                authorName: op?.string("name"),
                authorUid: op?.int("uid"),
                views: topic.string("views").flatMap { Int($0) } ?? topic.int("views"),
                comments: topic.int("comments"),
                lastActive: topic.date("lastCommentDate"),
                categoryName: topic.string("categoryWord"),
                pinned: topic.bool("pined") ?? false,
                award: topic.bool("award") ?? false,
                locked: topic.bool("locked") ?? false,
                readLimit: ReadLimit.of(topic.int("rank") ?? 0)
            )
        }
    }
}

/// 解析帖子页：楼层数据来自内嵌 JSON，正文来自站点渲染好的 HTML，两者用 commentId 对应
enum PostPageParser {
    static func parse(_ html: String) -> PostPage? {
        guard let post = PageConfig.read(html)?.object("postData"), let postId = post.int("postId"), let doc = Html.parse(html) else {
            return nil
        }
        let content = ContentParser(postId: postId)
        let op = post.object("op")
        return PostPage(
            id: postId,
            title: post.string("title") ?? "",
            op: op.flatMap { op in op.int("uid").map { SiteUser(uid: $0, name: op.string("name")) } },
            category: post.string("category"),
            categoryName: post.string("categoryWord"),
            views: post.string("views").flatMap { Int($0) },
            page: post.int("postPage") ?? 1,
            pageCount: post.int("postPageCount") ?? 1,
            collectionCount: post.int("collectionCount") ?? 0,
            collected: post.bool("collected") ?? false,
            award: post.flag("award"),
            locked: post.flag("locked"),
            readLimit: ReadLimit.of(post.int("rank") ?? 0),
            comments: post.objects("comments").compactMap { parseComment($0, doc, content) }.uniqued(by: \.id)
        )
    }

    private static func parseComment(_ json: JSONObject, _ doc: HtmlElement, _ content: ContentParser) -> Comment? {
        guard let id = json.int("commentId"),
              let poster = json.object("poster"),
              let article = doc.first(".content-item[data-comment-id=\(id)] article.post-content"),
              let floor = json.int("floorIndex") else { return nil }
        let time = json.object("time")
        return Comment(
            id: id,
            floor: floor,
            hot: json.bool("hot") ?? false,
            pinned: json.bool("pined") ?? false,
            author: Author(
                user: SiteUser(uid: poster.int("uid"), name: poster.string("name")),
                isOp: poster.bool("isOp") ?? false,
                roles: parseRoles(poster.objects("roles"))
            ),
            createdAt: time?.string("createdDate").flatMap(parseSiteDate),
            editedAt: time?.string("editedDate").flatMap(parseSiteDate),
            markdown: json.string("markdown") ?? "",
            upvoted: json.bool("upvoted") ?? false,
            liked: json.bool("liked") ?? false,
            disliked: json.bool("disliked") ?? false,
            upvoteCount: json.int("upvoteCount") ?? 0,
            likeCount: json.int("likeCount") ?? 0,
            dislikeCount: json.int("dislikeCount") ?? 0,
            body: content.parse(article),
            signature: json.string("signature").flatMap { html in
                html.isBlank ? nil : Html.parseFragment(html).map { content.parseBlocks($0).flatInlines() }
            } ?? []
        )
    }
}

/// 站点给的身份称号；kind 是网页上专门配了颜色的那几种身份之一，别的为 nil
public struct Role: Hashable, Sendable {
    public let text: String
    public let kind: RoleKind?
}

/// 网页样式表里专门配了颜色的身份，rawValue 是站点数据里的身份名
public enum RoleKind: String, Hashable, Sendable, CaseIterable {
    case owner = "creater"
    case admin
    case developer = "dev"
    case provider
    case aiService = "ai-service"
    case ispService = "isp-service"
    case agency
    case partner
    case channelOwner = "channel-owner"
    case blogOwner = "blog-owner"
    case arrange
    case recycler
    case fraud
    case banned
    case suspend
}

/// 站点数据里的身份列表，没有显示文字的不要
func parseRoles(_ items: [JSONObject]) -> [Role] {
    items.compactMap { item in
        guard let text = item.string("display_text"), !text.isBlank else { return nil }
        return Role(text: text, kind: item.string("name").flatMap(RoleKind.init(rawValue:)))
    }
}

/// 网页在中文环境下写时间的样子（浏览器的 toLocaleString），引用里的发布时间、管理记录的时间都照它
enum SiteTime {
    static func text(_ time: Date, zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: time)
        return String(format: "%d/%d/%d %02d:%02d:%02d", parts.year!, parts.month!, parts.day!, parts.hour!, parts.minute!, parts.second!)
    }
}
