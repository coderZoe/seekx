import Foundation

/// 记版本号的键
private let versionKey = "localData.version"

/// 本机数据的格式版本和升级。存在本机的结构都手写读法，写明每个字段在文件里的名字（`CodingKeys`）：第一版就有的字段照常读，
/// 后来加的字段用 `decodeIfPresent`、读不到时给默认值；一列互不相干的记录用 `decodeEach` 一条一条读
enum LocalData {
    /// 升级本机数据的每一步，第 n 项把第 n 版的数据升到第 n+1 版。
    /// 加字段、加设置、加选项不用加步骤（读的时候宽容）；改名、改结构、改含义、删掉后要清理时，在末尾加一步。
    /// 每一步都要能重复执行：做到一半 app 被结束，下次启动会从这一步重新做
    private static let upgrades: [() -> Void] = []

    /// 本机数据现在的格式版本，第一次发版时是 1
    private static let currentVersion = upgrades.count + 1

    /// 把本机数据升到现在的格式，要在读任何本机数据之前调。没有版本号的是新装的：删 app 不删钥匙串，先清掉上次装留下的，再记成现在的版本；
    /// 旧的从它那一版起一步步升，每做完一步就记下；比现在新的（装回了旧版）什么都不动
    static func upgrade() {
        let defaults = UserDefaults.standard
        var version = defaults.integer(forKey: versionKey)
        if version == 0 {
            SecretStore.removeAll()
            defaults.set(currentVersion, forKey: versionKey)
            return
        }
        while version < currentVersion {
            upgrades[version - 1]()
            version += 1
            defaults.set(version, forKey: versionKey)
        }
    }
}

/// 存在本机的一列互不相干的记录里的一条：读不出来时为 nil 并记一笔，不连累这一列的别的
nonisolated private struct LenientItem<Item: Decodable>: Decodable {
    let value: Item?

    init(from decoder: any Decoder) throws {
        do {
            value = try decoder.singleValueContainer().decode(Item.self)
        } catch {
            Diagnostics.failed("读本机的一条记录", error)
            value = nil
        }
    }
}

nonisolated extension JSONDecoder {
    /// 读存在本机的一列互不相干的记录：一条一条读，读不出的那条跳过，其余照常；整份不是一列时照样报错
    func decodeEach<Item: Decodable>(_ type: Item.Type, from data: Data) throws -> [Item] {
        try decode([LenientItem<Item>].self, from: data).compactMap(\.value)
    }
}

nonisolated extension KeyedDecodingContainer {
    /// 读 key 下面一列互不相干的记录，一条一条读，同 `JSONDecoder.decodeEach`
    func decodeEach<Item: Decodable>(_ type: Item.Type, forKey key: Key) throws -> [Item] {
        try decode([LenientItem<Item>].self, forKey: key).compactMap(\.value)
    }
}
