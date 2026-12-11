import Foundation

private let fileName = "search-history.json"

/// 搜什么，和网页搜索框的种类一样：帖子（category 是分区的代号，nil 是全部分区）或用户
nonisolated public enum SearchScope: Codable, Hashable, Sendable {
    case posts(category: String?)
    case users
}

/// 搜过的一次：搜的词和当时搜的种类
nonisolated public struct SearchEntry: Codable, Hashable, Sendable {
    public let query: String
    public let scope: SearchScope

    public init(query: String, scope: SearchScope) {
        self.query = query
        self.scope = scope
    }
}

/// 搜索历史，照网页搜索框：每搜一次记一条排到最前，词和种类都一样的只留最新那条，最多 `maxSearchHistory` 条；按身份存在本机。
/// 要显示它的界面盯着它
public final class SearchHistory: ObservableObject {
    private let records: IdentityRecords<SearchEntry, SearchEntry>

    init(sessionStore: SessionStore) {
        records = IdentityRecords(sessionStore: sessionStore, fileName: fileName, limit: maxSearchHistory, key: { $0 })
        records.willChange = { [weak self] in self?.objectWillChange.send() }
    }

    /// 当前身份搜过的，从新到旧
    public var entries: [SearchEntry] { records.records.all }

    public func add(_ entry: SearchEntry) {
        records.put(entry) { _ in entry }
    }

    public func remove(_ entry: SearchEntry) {
        records.remove([entry])
    }

    /// 删掉当前身份的全部搜索历史
    public func clear() {
        records.remove(Set(records.records.all))
    }

    /// 所有身份的搜索历史在本机占多少字节
    func storedBytes() -> Int {
        records.storedBytes()
    }

    /// 删掉所有身份的搜索历史
    func clearAll() {
        records.clearAll()
    }
}
