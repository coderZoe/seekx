/// 帖子里的交易风险提醒，照站点自己的脚本：交易和拼车帖按楼主的 uid 查一次等级，不超过 1 级时提醒
enum PostRisk {
    private static let checkedCategories: Set<String> = ["trade", "carpool"]
    private static let riskyOpLevel = 1
    private static let alertText = "『温馨提醒』检测到楼主用户等级在lv1以下，交易需要通过中介，禁止发起拼车"

    static func checks(_ category: String?) -> Bool { category.map(checkedCategories.contains) ?? false }

    static func alert(_ category: String?, opLevel: Int) -> String? {
        checks(category) && opLevel <= riskyOpLevel ? alertText : nil
    }
}
