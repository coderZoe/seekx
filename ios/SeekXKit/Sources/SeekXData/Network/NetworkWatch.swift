@_spi(SiteAccess) import SeekXCore
import CFNetwork
import Foundation
import Network
import UIKit

/// 系统给站点设的 HTTP 代理（测连接时照系统网络经它连）
struct SystemHTTPProxy {
    let host: String
    let port: UInt16
}

/// 系统给 app 的网络：手机给站点设没设代理（HTTP、HTTPS、SOCKS 代理或自动代理配置都算），网络换没换。
/// iOS 上 app 能可靠读到的只有系统代理；只开了 VPN、没设系统代理时读不出来，这时照常直连，连接由 VPN 接管（2026-12-09 用户定）。
/// 网络变了（Wi-Fi 和流量之间切换、开关 VPN）或者回到 app 时重新读代理；网络变了调 onNetworkChange，代理变了调 onProxiedChange
final class NetworkWatch {
    /// 手机给站点设了代理
    private(set) var proxied: Bool

    var onNetworkChange: () -> Void = {}
    var onProxiedChange: () -> Void = {}

    private let monitor = NWPathMonitor()
    private var path: String?
    private var activation: NSObjectProtocol?

    init() {
        proxied = Self.siteProxied
        monitor.pathUpdateHandler = { [weak self] path in
            let summary = "\(path.status)|" + path.availableInterfaces.map(\.name).joined(separator: ",")
            Task { @MainActor in self?.pathChanged(summary) }
        }
        monitor.start(queue: DispatchQueue(label: "seekx.network-watch"))
        activation = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.readProxy() }
        }
    }

    /// 系统给 host 设的 HTTP 代理，没有、不是 HTTP 代理或者端口不对时为 nil
    func httpProxy(for host: String) -> SystemHTTPProxy? {
        guard let url = URL(string: "https://\(host)/"),
              let first = Self.proxies(for: url).first,
              first.type == kCFProxyTypeHTTP || first.type == kCFProxyTypeHTTPS,
              let proxyHost = first.host, let port = first.port.flatMap(UInt16.init(exactly:)) else { return nil }
        return SystemHTTPProxy(host: proxyHost, port: port)
    }

    private func pathChanged(_ summary: String) {
        let changed = path != nil && path != summary
        path = summary
        readProxy()
        if changed { onNetworkChange() }
    }

    private func readProxy() {
        let now = Self.siteProxied
        guard now != proxied else { return }
        proxied = now
        onProxiedChange()
    }

    private static let site = URL(string: NodeSeek.baseUrl + "/")!

    /// 手机现在给站点设没设代理
    private static var siteProxied: Bool { proxies(for: site).contains { $0.type != kCFProxyTypeNone } }

    /// 系统给 url 设的代理，按系统的先后
    private static func proxies(for url: URL) -> [SystemProxyEntry] {
        guard let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue(),
              let list = CFNetworkCopyProxiesForURL(url as CFURL, settings).takeRetainedValue() as? [[CFString: Any]] else { return [] }
        return list.map { entry in
            SystemProxyEntry(
                type: (entry[kCFProxyTypeKey] as? String).map { $0 as CFString } ?? kCFProxyTypeNone,
                host: entry[kCFProxyHostNameKey] as? String,
                port: (entry[kCFProxyPortNumberKey] as? NSNumber)?.intValue
            )
        }
    }
}

/// 系统代理列表里的一项
private struct SystemProxyEntry {
    let type: CFString
    let host: String?
    let port: Int?
}
