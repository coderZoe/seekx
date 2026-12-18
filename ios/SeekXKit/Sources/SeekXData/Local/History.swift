@_spi(SiteAccess) import SeekXCore
import Combine
import Foundation

private let fileName = "history.json"

/// 浏览历史里的一个帖子，都是看的时候记下的：标题、分区、阅读权限、楼主（不知道时没有）、几时看的。浏览数、回复数这些会变的不记
nonisolated public struct Visit: Codable, Hashable, Sendable {
    public let postId: Int
    public let title: String
    public let category: String?
    private let rank: Int
    public let opUid: Int?
    public let opName: String?
    public let viewedAt: Date

    fileprivate init(postId: Int, title: String, category: String?, readLimit: ReadLimit?, op: SiteUser?) {
        self.postId = postId
        self.title = title
        self.category = category
        rank = ReadLimit.rankOf(readLimit)
        opUid = op?.uid
        opName = op?.name
        viewedAt = .now
    }

    public var readLimit: ReadLimit? { ReadLimit.of(rank) }

    /// 标题或楼主的名字里有没有 text，不分大小写
    public func matches(_ text: String) -> Bool {
        title.range(of: text, options: .caseInsensitive) != nil || opName?.range(of: text, options: .caseInsensitive) != nil
    }
}

/// 存在本机的格式（规矩见 `LocalData`）
nonisolated extension Visit {
    private enum CodingKeys: String, CodingKey {
        case postId = "postId", title = "title", category = "category", rank = "rank", opUid = "opUid", opName = "opName", viewedAt = "viewedAt"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        postId = try c.decode(Int.self, forKey: .postId)
        title = try c.decode(String.self, forKey: .title)
        category = try c.decodeIfPresent(String.self, forKey: .category)
        rank = try c.decode(Int.self, forKey: .rank)
        opUid = try c.decodeIfPresent(Int.self, forKey: .opUid)
        opName = try c.decodeIfPresent(String.self, forKey: .opName)
        viewedAt = try c.decode(Date.self, forKey: .viewedAt)
    }
}

/// 浏览历史，按身份存在本机：点开帖子、内容取到时记一条，同一个帖子再看时换上新的标题和时间并排到最前。
/// 要显示看过的帖子的界面盯着它：记录变了、"标出看过的帖子"开关变了都会通知
public final class History: ObservableObject {
    private let records: IdentityRecords<Int, Visit>
    private let settings: Settings
    private var markSetting: AnyCancellable?

    init(sessionStore: SessionStore, settings: Settings) {
        records = IdentityRecords(sessionStore: sessionStore, fileName: fileName, limit: maxVisits, key: \.postId)
        self.settings = settings
        records.willChange = { [weak self] in self?.objectWillChange.send() }
        markSetting = settings.$markVisited.dropFirst().sink { [weak self] _ in self?.objectWillChange.send() }
    }

    /// 当前身份看过的帖子，从新到旧
    public var visits: Records<Int, Visit> { records.records }

    /// 帖子列表里要标成看过的帖子：设置里打开了"标出看过的帖子"时是看过的帖子，关掉时没有
    public var marked: Records<Int, Visit> { settings.markVisited ? records.records : Records() }

    /// 看了一个帖子：op 是楼主，不知道时为 nil
    public func record(postId: Int, title: String, category: String?, readLimit: ReadLimit?, op: SiteUser?) {
        records.put(postId) { _ in Visit(postId: postId, title: title, category: category, readLimit: readLimit, op: op) }
    }

    /// 所有身份的浏览历史在本机占多少字节
    func storedBytes() -> Int {
        records.storedBytes()
    }

    /// 删掉所有身份的浏览历史
    func clearAll() {
        records.clearAll()
    }

    /// 删掉这些帖子的记录，返回删掉的那几条，撤销时交给 `restore`
    public func remove(_ postIds: Set<Int>) -> [Visit] {
        let removed = visits.all.filter { postIds.contains($0.postId) }
        records.remove(postIds)
        return removed
    }

    /// 把删掉的几条按看的时间放回去，和没删过一样：删了以后又看的排在它们前面，超过上限时去掉最旧的
    public func restore(_ removed: [Visit]) {
        records.insert(removed) { $0.viewedAt > $1.viewedAt }
    }
}
