/// 自定义首页版块，和网页设置页的"自定义首页版块"一致，一次改一个分区，提示用网页的原话
enum HomeSections {
    private static let path = "/api/homepage"
    private static let loadFailed = "获取服务器端配置失败"
    private static let saveFailed = "更新服务器端配置失败"

    static let url = siteApi(path)

    /// 能选的分区和现在显不显示：回复里是我选过的分区（站点给的是 1 和 0），没选过的用分区的默认
    static func sections(_ text: String, categories: [Category]) throws -> [HomeSection] {
        let choices = try Responses.accepted(text, refused: loadFailed).objects("data").reduce(into: [String: Bool]()) { choices, item in
            if let category = item.string("category") { choices[category] = item.truthy("showInIndex") }
        }
        return categories.filter(\.customizable).map { HomeSection(category: $0, shown: choices[$0.key] ?? $0.inHome) }
    }

    static func request(category: String, shown: Bool) -> SiteRequest {
        let choice: KeyValuePairs<String, Any?> = ["category": category, "showInIndex": shown]
        return SiteRequest(path: path, body: Requests.json(["data": [choice]]))
    }

    static func checkSaved(_ text: String) throws {
        try Responses.accepted(text, refused: saveFailed)
    }
}
