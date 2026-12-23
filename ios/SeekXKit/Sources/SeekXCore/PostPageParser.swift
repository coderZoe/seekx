import Foundation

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
