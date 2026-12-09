import Foundation

/// 属于账号的本机数据文件：每个身份一个文件夹，按 uid 分开，没登录也算一个身份；退出登录不删。只是算路径和读文件大小，在哪个线程上都能用
nonisolated enum AccountFiles {
    private static let root = URL.applicationSupportDirectory.appending(path: "accounts", directoryHint: .isDirectory)

    private static let cacheRoot = URL.cachesDirectory.appending(path: "accounts", directoryHint: .isDirectory)

    /// 这个身份名叫 name 的文件
    static func url(_ who: Identity, _ name: String) -> URL {
        root.appending(path: folder(who), directoryHint: .isDirectory).appending(path: name)
    }

    /// 这个身份名叫 name 的缓存文件：存的是能再从站点取到的内容，手机空间不够时系统可能删掉
    static func cacheUrl(_ who: Identity, _ name: String) -> URL {
        cacheRoot.appending(path: folder(who), directoryHint: .isDirectory).appending(path: name)
    }

    /// 所有身份名叫 name 的文件
    static func all(_ name: String) -> [URL] {
        files(named: name, in: root)
    }

    /// 所有身份名叫 name 的缓存文件
    static func allCaches(_ name: String) -> [URL] {
        files(named: name, in: cacheRoot)
    }

    /// 这些文件一共多少字节，不在了的不算
    static func bytes(_ files: [URL]) -> Int {
        files.reduce(0) { total, file in total + ((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    private static func files(named name: String, in folder: URL) -> [URL] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return folders.map { $0.appending(path: name) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    private static func folder(_ who: Identity) -> String {
        who.uid.map { "account-\($0)" } ?? "account-guest"
    }
}
