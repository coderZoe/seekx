import Foundation
import Security

/// 本机加密保存的文字：放进系统钥匙串，只在这台设备、开机解过一次锁以后能读，不随备份带到别的设备
nonisolated struct SecretStore: Sendable {
    /// 钥匙串里这一组的名字，比如记住的账号密码、图床密钥各一组
    let service: String

    /// 这一项，没有或读不出来时为 nil
    func get(_ entry: String) -> String? {
        var query = base(entry)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            if status != errSecItemNotFound { Diagnostics.failed("读钥匙串", KeychainError(status: status)) }
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    /// 存没存这一项，只看有没有、不读出来
    func contains(_ entry: String) -> Bool {
        SecItemCopyMatching(base(entry) as CFDictionary, nil) == errSecSuccess
    }

    func put(_ entry: String, _ value: String) {
        let data = Data(value.utf8)
        let status = SecItemUpdate(base(entry) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        guard status == errSecItemNotFound else {
            if status != errSecSuccess { Diagnostics.failed("写钥匙串", KeychainError(status: status)) }
            return
        }
        var item = base(entry)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let added = SecItemAdd(item as CFDictionary, nil)
        if added != errSecSuccess { Diagnostics.failed("写钥匙串", KeychainError(status: added)) }
    }

    func remove(_ entry: String) {
        SecItemDelete(base(entry) as CFDictionary)
    }

    /// 删掉 app 在钥匙串里存的所有东西，每一组都删
    static func removeAll() {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword] as CFDictionary)
    }

    private func base(_ entry: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: entry]
    }
}

/// 钥匙串出的错，status 是系统给的代码
nonisolated struct KeychainError: Error {
    let status: OSStatus
}

/// 记住的账号密码
nonisolated public struct Credentials: Codable, Hashable, Sendable, CustomStringConvertible {
    public let username: String
    public let password: String

    public var description: String { "Credentials(***)" }
}

/// 存在本机的格式（规矩见 `LocalData`）
nonisolated extension Credentials {
    private enum CodingKeys: String, CodingKey {
        case username = "username", password = "password"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        username = try c.decode(String.self, forKey: .username)
        password = try c.decode(String.self, forKey: .password)
    }
}

/// 本机加密保存记住的账号密码，每个账号一份
nonisolated struct CredentialStore: Sendable {
    private let secrets = SecretStore(service: "com.coderzoe.seekx.credentials")

    /// uid 这个账号记住的账号密码；保存的内容读不出来时当作没有记住
    func load(_ uid: Int) -> Credentials? {
        guard let stored = secrets.get(entry(uid)) else { return nil }
        do {
            return try JSONDecoder().decode(Credentials.self, from: Data(stored.utf8))
        } catch {
            Diagnostics.failed("读记住的账号", error)
            return nil
        }
    }

    func save(_ uid: Int, _ credentials: Credentials) {
        do {
            secrets.put(entry(uid), String(decoding: try JSONEncoder().encode(credentials), as: UTF8.self))
        } catch {
            Diagnostics.failed("存记住的账号", error)
        }
    }

    func clear(_ uid: Int) {
        secrets.remove(entry(uid))
    }

    /// uid 这个账号的密码改成了 password：记住了它的账号密码时换成新密码，没记住时不动
    func passwordChanged(_ uid: Int, to password: String) {
        guard let saved = load(uid) else { return }
        save(uid, Credentials(username: saved.username, password: password))
    }

    private func entry(_ uid: Int) -> String { "login-\(uid)" }
}
