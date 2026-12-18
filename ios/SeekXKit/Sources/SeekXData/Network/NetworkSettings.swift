import Foundation

private let modeKey = "network.mode"
private let nodesKey = "network.cloudflare.nodes"
private let fixedKey = "network.cloudflare.fixed"
private let bestKey = "network.cloudflare.best"
private let nodeSeparator = ","

/// 节点列表一开始的几个：NodeSeek 自己在 Cloudflare 上的地址（2026-12-02 在国外查到）。Cloudflare 的节点哪个站点都能连
private let defaultNodes = ["104.26.10.72", "104.26.11.72", "172.67.70.75"]

/// 存着的网络配置：选的连法、直连用的节点列表、固定用的节点、自动优选挑中的节点
final class NetworkSettings {
    private let defaults = UserDefaults.standard

    /// 选的连法，没选过时是免代理直连
    var mode: ConnectionMode {
        get { defaults.string(forKey: modeKey).flatMap(ConnectionMode.init(rawValue:)) ?? .direct }
        set { defaults.set(newValue.rawValue, forKey: modeKey) }
    }

    /// 节点列表，按加进来的先后；没存过时是一开始的那几个
    var nodes: [String] {
        get {
            let stored = defaults.string(forKey: nodesKey)?.split(separator: nodeSeparator).map(String.init) ?? []
            return stored.isEmpty ? defaultNodes : stored
        }
        set { defaults.set(newValue.joined(separator: nodeSeparator), forKey: nodesKey) }
    }

    /// 固定用的节点，自动优选时为 nil
    var fixed: String? {
        get { defaults.string(forKey: fixedKey) }
        set { store(newValue, fixedKey) }
    }

    /// 自动优选挑中的节点，还没挑过时为 nil
    var best: String? {
        get { defaults.string(forKey: bestKey) }
        set { store(newValue, bestKey) }
    }

    private func store(_ value: String?, _ key: String) {
        if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
    }
}
