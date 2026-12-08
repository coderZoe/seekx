/// 按账号记在本机的小设置（存在系统的 UserDefaults 里）：每个账号一个键，没登录时不记
enum AccountDefaults {
    /// uid 这个账号的 name 存在哪个键下
    static func key(_ name: String, _ uid: Int) -> String {
        "\(name).account-\(uid)"
    }
}
