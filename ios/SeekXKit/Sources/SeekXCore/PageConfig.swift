import Foundation

/// 页面内嵌的 base64 JSON，即网页脚本里的 window.__config__
enum PageConfig {
    private static let tempScript = UTF16Regex("<script id=\"temp-script\" type=\"application/json\">([^<]*)</script>")

    static func read(_ html: String) -> JSONObject? {
        guard let raw = tempScript.firstMatch(in: html)?.group(1),
              let decoded = Data(base64Encoded: raw.trimmed, options: .ignoreUnknownCharacters) else { return nil }
        return JSONObject(text: String(decoding: decoded, as: UTF8.self))
    }

    static func pageInfo(_ config: JSONObject) -> PageInfo {
        PageInfo(account: config.object("user").flatMap(account), categories: categories(config))
    }

    static func account(json: String) -> MyAccount? { JSONObject(text: json).flatMap(account) }

    private static func categories(_ config: JSONObject) -> [Category] {
        (config.array("allCategory") ?? []).compactMap { item in
            guard let category = (item as? [String: Any]).map(JSONObject.init), let key = category.string("key") else { return nil }
            return Category(
                key: key,
                name: category.string("cn_text") ?? key,
                adminOnly: category.bool("adminOnly") ?? false,
                inHome: category.truthy("showInIndex"),
                customizable: category.bool("customizable") ?? false
            )
        }
    }

    private static func account(_ user: JSONObject) -> MyAccount? {
        guard let uid = user.int("member_id") else { return nil }
        return MyAccount(
            user: CurrentUser(uid: uid, name: user.string("member_name"), level: user.int("rank") ?? 0, admin: user.bool("isAdmin") ?? false),
            balance: Balance(coin: user.int("coin") ?? 0, stardust: user.int("stardust") ?? 0),
            collections: user.int("collectionCount") ?? 0,
            unread: Inbox.unreadCounts(user.object("unViewedCount"))
        )
    }
}
