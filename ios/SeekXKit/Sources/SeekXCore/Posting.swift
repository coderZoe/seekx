/// 发帖页下面的"重要提醒"：标题、几条规则和最后一句
public struct PostingNotice: Hashable, Sendable {
    public let title: String
    public let rules: [String]
    public let closing: String
}

/// 发新帖和编辑主楼的规则，照网页发帖页和帖子页共用的编辑器：检查和确认的原话、阅读限制的选项、"重要提醒"
enum Posting {
    private static let titleMissing = "标题不能为空"
    private static let categoryMissing = "请选择正确的板块"
    private static let inside = "inside"
    private static let insideFee = "发内板需要收取5鸡腿手续费，是否继续？"
    private static let privateFee = "公开帖子设为私有需要收取10鸡腿手续费，是否继续？"

    static let notice = PostingNotice(
        title: "重要提醒",
        rules: [
            "敏感话题请发“内版”，可在板块选项中找到",
            "推广自己的发卡站，或者涉及大量出售，必须发在推广版块",
            "提倡理性讨论，禁止人身攻击",
        ],
        closing: "不遵守以上规则会被惩罚或者封号"
    )

    static let page = sitePage("/new-discussion")

    /// 照网页点发布时的顺序检查：先标题（去掉首尾空白后不能是空的），再板块；正文网页不查
    static func problem(title: String, category: Category?) -> String? {
        if title.isBlank { return titleMissing }
        return category == nil ? categoryMissing : nil
    }

    /// 编辑主楼时网页只查标题；板块编辑时改不了
    static func editProblem(title: String) -> String? { title.isBlank ? titleMissing : nil }

    /// 发到这个板块要先确认的扣费说明，不用确认时为 nil
    static func fee(_ category: Category) -> String? { category.key == inside ? insideFee : nil }

    /// 编辑主楼时阅读限制从 before 改成 after 要先确认的扣费说明：原来不是私有、改成私有时要，否则为 nil
    static func editFee(before: ReadLimit?, after: ReadLimit?) -> String? {
        after == .private && before != .private ? privateFee : nil
    }

    /// 发帖能选的板块：站点给的分区去掉只有管理员能用的
    static func categories(_ all: [Category]) -> [Category] { all.filter { !$0.adminOnly } }

    /// 阅读限制的选项：公开、Lv1 到自己的等级、私有，网页的默认是公开
    static func readLimits(myLevel: Int) -> [ReadLimit?] {
        [nil] + (myLevel >= 1 ? (1...myLevel).map { ReadLimit.level($0) } : []) + [.private]
    }

    /// 阅读限制在网页下拉框里的写法
    static func readLimitText(_ limit: ReadLimit?) -> String {
        switch limit {
        case nil: "公开"
        case .private: "私有"
        case .level(let level): "Lv\(level)"
        }
    }
}
