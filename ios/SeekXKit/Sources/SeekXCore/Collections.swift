public struct CollectResult: Hashable, Sendable {
    public let collected: Bool
    public let count: Int?
}

/// 我的收藏：收藏的帖子，收藏和取消收藏。站点只给登录的账号自己看
enum Collections {
    static func listUrl(_ page: Int) -> SiteAddress { siteApi("/api/statistics/list-collection?page=\(page)") }

    static func posts(_ text: String, page: Int) throws -> ItemsPage<MemberPost, Int> {
        openEndedPage(try Responses.accepted(text).objects("collections").compactMap(Members.post), page: page)
    }

    static func request(_ postId: Int, collected: Bool) -> SiteRequest {
        SiteRequest(
            path: "/api/statistics/collection",
            body: Requests.json(["postId": postId, "action": collected ? Requests.add : Requests.remove])
        )
    }

    static func result(_ text: String) throws -> CollectResult {
        let json = try Responses.accepted(text)
        return CollectResult(collected: json.string("message") == "added", count: json.int("postCollectionCount"))
    }
}
