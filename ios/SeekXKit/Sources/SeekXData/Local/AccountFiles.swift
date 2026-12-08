import Foundation

/// 属于账号的本机数据文件：每个身份一个文件夹，按 uid 分开，没登录也算一个身份；退出登录不删
enum AccountFiles {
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

    private static func folder(_ who: Identity) -> String {
        who.uid.map { "account-\($0)" } ?? "account-guest"
    }
}
