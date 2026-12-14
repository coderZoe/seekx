@_spi(SiteAccess) import SeekXCore
import Foundation
import WebKit

/// 本机记着要删的网页数据
private let discardedKey = "web-data.discarded"

/// 网页数据：每个账号一套，Cookie、网页存储、网页缓存都分开，没登录时用默认那套（标识为 nil）。
/// 按标识分开（`WKWebsiteDataStore(forIdentifier:)`）要 iOS 17 起，更早的系统所有账号都用默认那套（`separate` 为 false）。
/// `selected` 是现在用的那套，新建的站点网页和原生请求都用它
final class WebData {
    /// 能不能每个账号一套
    let separate: Bool
    private let tokens: SiteTokenStore
    private let defaults = UserDefaults.standard
    private var stores: [UUID: WKWebsiteDataStore] = [:]

    /// 现在用的那套，nil 是默认那套
    var selected: UUID?

    init(tokens: SiteTokenStore) {
        self.tokens = tokens
        if #available(iOS 17, *) { separate = true } else { separate = false }
        Task { await deleteDiscarded() }
    }

    /// 给一次登录开一套新的网页数据；不能分开时为 nil，用默认那套
    func create() -> UUID? {
        separate ? UUID() : nil
    }

    /// 这一套网页数据，nil 是默认那套
    func store(_ id: UUID?) -> WKWebsiteDataStore {
        guard #available(iOS 17, *), let id else { return .default() }
        if let store = stores[id] { return store }
        let store = WKWebsiteDataStore(forIdentifier: id)
        stores[id] = store
        return store
    }

    /// 不再用的一套：它的站点令牌马上删掉；网页数据还有网页在用时删不掉，记下来下次打开 app 时删
    func discard(_ id: UUID) {
        tokens.discard(id)
        stores[id] = nil
        let names = Set(defaults.stringArray(forKey: discardedKey) ?? [])
        defaults.set(Array(names.union([id.uuidString])), forKey: discardedKey)
    }

    /// 网页自己的缓存（不含 Cookie 和网页存储）在磁盘上大约多少字节：系统不给每套各占多少，按 app 缓存目录里网页的那一份算
    nonisolated static func cachedBytes() -> Int {
        let folder = URL.cachesDirectory.appending(path: Bundle.main.bundleIdentifier ?? "", directoryHint: .isDirectory).appending(path: "WebKit", directoryHint: .isDirectory)
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey])?.compactMap { $0 as? URL } ?? []
        return files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    /// 清掉每一套网页数据里网页自己的缓存，登录状态（Cookie）和网页存储不动
    func clearCaches() async {
        let kinds: Set<String> = [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeFetchCache, WKWebsiteDataTypeOfflineWebApplicationCache]
        for id in await all() {
            await store(id).removeData(ofTypes: kinds, modifiedSince: .distantPast)
        }
    }

    /// 现在还在的每一套，默认那套是 nil
    func all() async -> [UUID?] {
        guard #available(iOS 17, *) else { return [nil] }
        return [nil] + (await WKWebsiteDataStore.allDataStoreIdentifiers).map(Optional.some)
    }

    /// 删掉上次记下不用的那几套，删不掉的留到下次
    private func deleteDiscarded() async {
        guard #available(iOS 17, *) else { return }
        let names = defaults.stringArray(forKey: discardedKey) ?? []
        guard !names.isEmpty else { return }
        var left: [String] = []
        for name in names {
            guard let id = UUID(uuidString: name) else { continue }
            do {
                try await WKWebsiteDataStore.remove(forIdentifier: id)
            } catch {
                Diagnostics.failed("删掉不用的网页数据", error)
                left.append(name)
            }
        }
        defaults.set(left, forKey: discardedKey)
    }
}

/// 本机存站点令牌的键
private let tokenKeyPrefix = "site-tokens"

/// 站点令牌，按网页数据分开存：站点网页把它们存在网页的本地存储里，app 自己发请求，就由 app 照样每套网页数据存一份
final class SiteTokenStore {
    private let defaults = UserDefaults.standard

    func read(_ webData: UUID?) -> SiteTokens {
        SiteTokens(security: defaults.string(forKey: key(webData, "security")), csrf: defaults.string(forKey: key(webData, "csrf")))
    }

    func write(_ webData: UUID?, _ tokens: SiteTokens) {
        defaults.set(tokens.security, forKey: key(webData, "security"))
        defaults.set(tokens.csrf, forKey: key(webData, "csrf"))
    }

    /// 不再用的一套网页数据，它的令牌一起删掉
    func discard(_ webData: UUID) {
        defaults.removeObject(forKey: key(webData, "security"))
        defaults.removeObject(forKey: key(webData, "csrf"))
    }

    private func key(_ webData: UUID?, _ kind: String) -> String {
        "\(tokenKeyPrefix)/\(webData?.uuidString ?? "default")/\(kind)"
    }
}
