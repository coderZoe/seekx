/// 屏蔽名单，和网页设置里的"屏蔽用户"一致：整份取，按名字添加，按 uid 删除
enum Blocks {
    static let listUrl = siteApi("/api/block-list/list")

    static func list(_ text: String) throws -> [SiteUser] {
        try Responses.accepted(text).objects("data").compactMap { item in
            item.int("block_member_id").map { SiteUser(uid: $0, name: item.string("block_member_name")) }
        }
    }

    static func addRequest(_ name: String) -> SiteRequest {
        SiteRequest(path: "/api/block-list/add", body: Requests.json(["block_member_name": name]))
    }

    static func removeRequest(_ uid: Int) -> SiteRequest {
        SiteRequest(path: "/api/block-list/del", body: Requests.json(["block_member_id": uid]))
    }
}
