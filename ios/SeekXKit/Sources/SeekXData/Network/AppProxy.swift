import Foundation
import Network

private let kindKey = "network.proxy.kind"
private let hostKey = "network.proxy.host"
private let portKey = "network.proxy.port"
private let usernameEntry = "username"
private let passwordEntry = "password"
private let portRange = 1...65535
/// SOCKS5 的用户名、密码各最长多少字节（RFC 1929 用一个字节写长度）
private let socksFieldMax = 255

/// App 代理的类型
public enum ProxyKind: String, CaseIterable, Sendable {
    // 存在本机的值写死，不跟着名字变
    case http = "http", socks5 = "socks5"
}

/// 只给这个 app 用的代理：类型、地址、端口，代理要求登录时的用户名和密码（不要求时都是 nil）
public struct ProxyServer: Equatable, Sendable, CustomStringConvertible {
    public let kind: ProxyKind
    public let host: String
    public let port: Int
    public let username: String?
    public let password: String?

    /// 地址加端口，IPv6 地址加方括号
    public var address: String {
        host.contains(":") ? "[\(host)]:\(port)" : "\(host):\(port)"
    }

    public var description: String { "\(kind.rawValue) \(address)" }

    /// 系统网络库和网页用的代理设置（iOS 17 起才有）：HTTP 代理用 CONNECT 转接，SOCKS5 把域名交给代理去查；要登录时带上用户名和密码
    @available(iOS 17, *)
    var configuration: ProxyConfiguration {
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: NWEndpoint.Port(integerLiteral: UInt16(port)))
        var configuration = kind == .http ? ProxyConfiguration(httpCONNECTProxy: endpoint) : ProxyConfiguration(socksv5Proxy: endpoint)
        if let username { configuration.applyCredential(username: username, password: password ?? "") }
        return configuration
    }
}

/// 代理服务器页填的：填得对时是要存的代理，不对时是给用户看的原因
enum ProxyInput {
    case valid(ProxyServer)
    case invalid(String)

    init(kind: ProxyKind, host: String, port: String, username: String, password: String) {
        let address = host.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        let number = Int(port.trimmingCharacters(in: .whitespaces))
        if address.isEmpty {
            self = .invalid("请填写地址")
        } else if address.contains(where: { $0.isWhitespace || $0 == "/" }) {
            self = .invalid("地址只填域名或 IP，不带 http://")
        } else if port.trimmingCharacters(in: .whitespaces).isEmpty {
            self = .invalid("请填写端口")
        } else if !portRange.contains(number ?? 0) {
            self = .invalid("端口要在 1 到 65535 之间")
        } else if username.isEmpty, !password.isEmpty {
            self = .invalid("填了密码也要填用户名")
        } else if kind == .socks5, username.utf8.count > socksFieldMax || password.utf8.count > socksFieldMax {
            self = .invalid("用户名和密码都不能超过 255 个字节")
        } else {
            self = .valid(ProxyServer(kind: kind, host: address, port: number ?? 0, username: username.isEmpty ? nil : username, password: username.isEmpty ? nil : password))
        }
    }
}

/// 存着的 App 代理：类型、地址、端口存在本机设置里，用户名和密码用系统钥匙串加密存
final class ProxySettings {
    private let defaults = UserDefaults.standard
    private let secrets = SecretStore(service: "com.coderzoe.seekx.proxy")

    /// 存着的代理，还没存过时为 nil
    private(set) var server: ProxyServer?

    init() {
        guard let kind = defaults.string(forKey: kindKey).flatMap(ProxyKind.init(rawValue:)),
              let host = defaults.string(forKey: hostKey),
              portRange.contains(defaults.integer(forKey: portKey)) else { return }
        let username = secrets.get(usernameEntry)
        server = ProxyServer(kind: kind, host: host, port: defaults.integer(forKey: portKey), username: username, password: username == nil ? nil : secrets.get(passwordEntry) ?? "")
    }

    func save(_ server: ProxyServer) {
        defaults.set(server.kind.rawValue, forKey: kindKey)
        defaults.set(server.host, forKey: hostKey)
        defaults.set(server.port, forKey: portKey)
        if let username = server.username {
            secrets.put(usernameEntry, username)
            secrets.put(passwordEntry, server.password ?? "")
        } else {
            secrets.remove(usernameEntry)
            secrets.remove(passwordEntry)
        }
        self.server = server
    }
}
