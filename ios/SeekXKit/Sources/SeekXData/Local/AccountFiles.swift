import Foundation

/// 属于账号的本机数据文件：每个身份一个文件夹，按 uid 分开，没登录也算一个身份；退出登录不删
enum AccountFiles {
    private static let root = URL.applicationSupportDirectory.appending(path: "accounts", directoryHint: .isDirectory)

    /// 这个身份名叫 name 的文件
    static func url(_ who: Identity, _ name: String) -> URL {
        root.appending(path: who.uid.map { "account-\($0)" } ?? "account-guest", directoryHint: .isDirectory).appending(path: name)
    }
}
