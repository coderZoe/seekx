import Foundation

/// 管理记录关联的帖子：floor 为 0 时是主帖，否则是那一层的评论
public struct RulingFloor: Hashable, Sendable {
    public let postId: Int
    public let floor: Int
}

/// 管理记录的一条，照网页管理记录页的一行：target 是被管的人，floor 是关联的帖子或评论（只管人时为 nil），actions 是"动作"那几行，admin 是管理员
public struct Ruling: Hashable, Sendable {
    public let id: Int
    public let target: SiteUser
    public let floor: RulingFloor?
    public let actions: [String]
    public let admin: SiteUser
    public let time: Date?
}

/// 网页的管理记录页（/ruling）：从新到旧一页页取，"动作"照网页的 formatAction 拼
enum Rulings {
    /// 每页的条数
    private static let perPage = 20
    /// 网页最多翻到第 100 页
    private static let maxPages = 100
    /// 没有关联帖子时 post_id 是这个数
    private static let noPost = -1

    static func url(_ page: Int) -> SiteAddress { siteApi("/api/admin/ruling/page-\(page)") }

    /// 第 page 页，取不到时的原因用站点的原话，站点没说时照网页写"获取失败"；版块名从 categories 里找
    static func page(_ text: String, page: Int, categories: [Category]) throws -> ItemsPage<Ruling, Int> {
        let json = try Responses.accepted(text, refused: "获取失败")
        let records = json.objects("data").compactMap { ruling($0, categories) }
        let total = json.int("total") ?? 0
        return numberedPage(records, page: page, pages: min(maxPages, (total + perPage - 1) / perPage))
    }

    private static func ruling(_ item: JSONObject, _ categories: [Category]) -> Ruling? {
        guard let id = item.int("id") else { return nil }
        let request = item.string("request").flatMap { JSONObject(text: $0) } ?? JSONObject([:])
        return Ruling(
            id: id,
            target: SiteUser(uid: item.int("target_member_id"), name: item.string("target_member_name")),
            floor: item.int("post_id").flatMap { $0 == noPost ? nil : RulingFloor(postId: $0, floor: item.int("floor_index") ?? 0) },
            actions: actions(request, categories),
            admin: SiteUser(uid: item.int("admin_member_id"), name: item.string("admin_member_name")),
            time: item.date("created_at")
        )
    }

    /// 管理员这次做了什么，一件一行，先后和字照网页
    private static func actions(_ request: JSONObject, _ categories: [Category]) -> [String] {
        var actions: [String] = []
        if let coin = request.object("coin") {
            actions.append("因“\(jsText(coin.values["reason"]))”被\(signed(coin.values["coin_diff"]))鸡腿")
        }
        if let stardust = request.object("stardust") {
            actions.append("\(signed(stardust.values["stardust_diff"]))星辰币")
        }
        if let summary = request.object("postSummary") {
            if summary.truthy("title") { actions.append("标题被改为\(jsText(summary.values["title"]))") }
            if summary.truthy("category") {
                let key = jsText(summary.values["category"])
                actions.append("移动到 \(categories.first { $0.key == key }?.name ?? key) 版块")
            }
            if summary.values.keys.contains("rank") { actions.append("阅读权限被改为\(jsText(summary.values["rank"]))") }
            if summary.values.keys.contains("locked") { actions.append(summary.truthy("locked") ? "锁定修改" : "解锁修改") }
            if summary.values.keys.contains("award") { actions.append(summary.truthy("award") ? "设为推荐阅读" : "取消设为推荐阅读") }
        }
        if let hide = request.object("hideComment") {
            let wholeUser = request.object("target")?.truthy("uid") == true
            let scope = wholeUser ? "全部" : ""
            let prefix = wholeUser ? "用户被" : ""
            actions.append(prefix + (hide.truthy("status") ? "隐藏\(scope)内容" : "取消隐藏\(scope)内容"))
        }
        if let pin = request.object("pinComment") {
            actions.append(pin.truthy("status") ? "置顶评论" : "取消置顶评论")
        }
        if let suspend = request.object("suspend") {
            actions.append("用户被" + (suspend.truthy("status") ? "禁言\(jsText(suspend.values["value"]))天" : "取消禁言"))
        }
        return actions
    }

    /// 值拼进网页的字里时的样子：字符串是它本身，数和真假照写，null 写 null，没有写 undefined
    private static func jsText(_ value: Any?) -> String {
        switch value {
        case nil: return "undefined"
        case is NSNull: return "null"
        default:
            if let text = JSONValue.text(value) { return text }
            guard let data = try? JSONSerialization.data(withJSONObject: value!) else { return "undefined" }
            return String(decoding: data, as: UTF8.self)
        }
    }

    /// 网页在不小于 0 的数前面补"+"，负数自带减号
    private static func signed(_ value: Any?) -> String {
        let negative = JSONValue.text(value).flatMap { Double($0) }.map { $0 < 0 } ?? false
        return (negative ? "" : "+") + jsText(value)
    }
}
