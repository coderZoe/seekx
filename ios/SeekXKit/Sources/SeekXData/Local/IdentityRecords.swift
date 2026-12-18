import Foundation

/// 一组记录现在的样子：问某一条在不在、一共几条、按顺序列出全部（最近放进来的在前）
public struct Records<Key: Hashable & Sendable, Item: Sendable>: Sendable {
    /// 全部记录，最近放进来的在前
    public let all: [Item]
    private let byKey: [Key: Item]

    /// 一条都没有
    public init() {
        all = []
        byKey = [:]
    }

    /// items 已经按先后排好、键不重复
    fileprivate init(_ items: [Item], key: (Item) -> Key) {
        all = items
        byKey = Dictionary(items.map { (key($0), $0) }, uniquingKeysWith: { first, _ in first })
    }

    public var count: Int { all.count }

    public var isEmpty: Bool { all.isEmpty }

    public func contains(_ key: Key) -> Bool { byKey[key] != nil }

    public subscript(key: Key) -> Item? { byKey[key] }
}

/// 本机记录文件的写入一个接一个地做，后改的不会被先改的盖掉
private let recordWrites = DispatchQueue(label: "com.coderzoe.seekx.records", qos: .utility)

/// 按身份存在本机的一组记录，存在那个身份的文件 fileName 里：按键索引，最近放进来的在前，最多 limit 条。
/// 换了身份时换成那个身份的记录；每次改动换成一份新的 `Records`，再在后台按顺序写回文件。记录要变之前调 `willChange`
final class IdentityRecords<Key: Hashable & Sendable, Item: Codable & Sendable> {
    /// 当前身份的记录
    private(set) var records: Records<Key, Item> {
        willSet { willChange?() }
    }

    /// 记录要变之前调：用它的入口在这里通知盯着它的界面
    var willChange: (() -> Void)?

    private let fileName: String
    private let limit: Int
    private let key: (Item) -> Key
    private var owner: Identity

    init(sessionStore: SessionStore, fileName: String, limit: Int, key: @escaping (Item) -> Key) {
        self.fileName = fileName
        self.limit = limit
        self.key = key
        owner = sessionStore.identity
        records = Records(Self.read(AccountFiles.url(sessionStore.identity, fileName), limit: limit, key: key), key: key)
        sessionStore.followIdentity { [weak self] who in self?.load(who) }
    }

    /// 什么也不做。Xcode 26 的编译器在最低支持 iOS 16 时，优化泛型类自动生成的 deinit 会崩溃，正式版编不出来；写出来就不会
    deinit {}

    /// 放进一条并排到最前面，已经有这个键时 make 拿到原来那条，可以留下原来的一部分
    func put(_ itemKey: Key, make: (Item?) -> Item) {
        let item = make(records[itemKey])
        save([item] + records.all.lazy.filter { self.key($0) != itemKey }.prefix(limit - 1))
    }

    func remove(_ keys: Set<Key>) {
        guard keys.contains(where: records.contains) else { return }
        save(records.all.filter { !keys.contains(key($0)) })
    }

    /// 把几条放回去：插到比它旧的第一条前面（newer(a, b) 说 a 是不是排在 b 前面，是记录本来的先后），已经有这个键的不放；超过上限时去掉最后面的
    func insert(_ items: [Item], newer: (Item, Item) -> Bool) {
        let back = items.filter { !records.contains(key($0)) }.sorted(by: newer)
        guard !back.isEmpty else { return }
        var all = records.all
        for item in back { all.insert(item, at: all.firstIndex { newer(item, $0) } ?? all.count) }
        save(Array(all.prefix(limit)))
    }

    /// 所有身份存的这组记录一共占多少字节：先等还没写完的写完
    func storedBytes() -> Int {
        recordWrites.sync { AccountFiles.bytes(AccountFiles.all(fileName)) }
    }

    /// 删掉所有身份存的这组记录，当前身份的跟着变空：排在还没写完的后面删
    func clearAll() {
        records = Records()
        let files = AccountFiles.all(fileName)
        recordWrites.async {
            for file in files {
                do {
                    try FileManager.default.removeItem(at: file)
                } catch {
                    Diagnostics.failed("删本机的记录", error)
                }
            }
        }
    }

    private func load(_ who: Identity) {
        owner = who
        records = Records(Self.read(AccountFiles.url(who, fileName), limit: limit, key: key), key: key)
    }

    private func save(_ items: [Item]) {
        records = Records(items, key: key)
        let url = AccountFiles.url(owner, fileName)
        recordWrites.async {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(items).write(to: url, options: .atomic)
            } catch {
                Diagnostics.failed("写本机的记录", error)
            }
        }
    }

    /// 读一个身份存的记录：先等这个文件还没写完的改动写完；没有文件时是空的，读不出来时记一笔、当成空的
    private static func read(_ url: URL, limit: Int, key: (Item) -> Key) -> [Item] {
        let data: Data? = recordWrites.sync {
            do {
                return try Data(contentsOf: url)
            } catch CocoaError.fileReadNoSuchFile {
                return nil
            } catch {
                Diagnostics.failed("读本机的记录", error)
                return nil
            }
        }
        guard let data else { return [] }
        do {
            var seen = Set<Key>()
            return try JSONDecoder().decodeEach(Item.self, from: data).filter { seen.insert(key($0)).inserted }.prefix(limit).map { $0 }
        } catch {
            Diagnostics.failed("读本机的记录", error)
            return []
        }
    }
}
