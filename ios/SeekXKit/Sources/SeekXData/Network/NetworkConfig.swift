@_spi(SiteAccess) import SeekXCore
import Combine
import Foundation

/// app 怎么连站点，存在本机的值写死，不跟着名字变
public enum ConnectionMode: String, CaseIterable, Sendable {
    /// 免代理直连：手机设了系统代理时暂停，照系统网络
    case direct = "direct"
    /// App 代理：只给这个 app 用的代理
    case proxy = "proxy"
    /// 照系统网络
    case system = "system"
}

/// 要直连的站点（被拦，都挂在 Cloudflare 上），网络配置页上一个个测；hosts 是用到的域名
public enum CheckedSite: CaseIterable, Sendable {
    case site, images

    public var hosts: [String] {
        switch self {
        case .site: [NodeSeek.host]
        case .images: [NodeSeek.imageApiHost, NodeSeek.imageCdnHost]
        }
    }
}

/// 一个站点测出来的样子
public enum SiteStatus: Sendable {
    case untested
    case checking
    /// 每个域名测出来的每一步
    case checked([HostCheck])

    /// 第一个没通的域名卡在的那一步，都通了或者还没测完时为 nil
    public var failure: (step: CheckStep, failure: CheckFailure)? {
        guard case .checked(let hosts) = self else { return nil }
        return hosts.lazy.compactMap(\.failure).first
    }

    /// 最慢的那个域名用了多久
    public var ms: Int {
        guard case .checked(let hosts) = self else { return 0 }
        return hosts.map(\.ms).max() ?? 0
    }
}

/// 网络配置：选的连法（免代理直连、App 代理、系统网络）、手机设没设系统代理、存着的 App 代理、直连用的节点（`nodes`），
/// 由这些算出 app 现在走的路，交给 `Connections`；另外测几个站点连不连得上
public final class NetworkConfig: ObservableObject {
    /// 选的连法，默认免代理直连
    @Published public private(set) var mode: ConnectionMode {
        didSet { apply() }
    }

    /// 手机给站点设了系统代理：选了直连时这时暂停，照系统网络连
    @Published public private(set) var proxied: Bool {
        didSet { apply() }
    }

    /// 存着的 App 代理，还没设过为 nil
    @Published public private(set) var proxyServer: ProxyServer? {
        didSet { apply() }
    }

    /// 每个站点测出来的样子
    @Published public private(set) var sites: [CheckedSite: SiteStatus] = Dictionary(uniqueKeysWithValues: CheckedSite.allCases.map { ($0, .untested) })

    /// 直连用的 Cloudflare 节点
    public let nodes: CloudflareNodes

    private let connections: Connections
    private let watch: NetworkWatch
    private let probe: SiteProbe
    private let proxySettings: ProxySettings
    private let saved: NetworkSettings
    init(connections: Connections, watch: NetworkWatch, probe: SiteProbe, proxySettings: ProxySettings) {
        self.connections = connections
        self.watch = watch
        self.probe = probe
        self.proxySettings = proxySettings
        let saved = NetworkSettings()
        self.saved = saved
        nodes = CloudflareNodes(saved: saved, probe: probe)
        mode = saved.mode
        proxied = watch.proxied
        proxyServer = proxySettings.server
        nodes.onInUseChange = { [weak self] in self?.apply() }
        connections.direct.onTrouble = { [nodes] in nodes.onTrouble() }
        watch.onProxiedChange = { [weak self] in
            guard let self else { return }
            proxied = self.watch.proxied
            measureIfDirect()
        }
        watch.onNetworkChange = { [weak self] in
            self?.connections.networkChanged()
            self?.measureIfDirect()
        }
        // 建好时就定好路，开头几个请求不会走被污染的 DNS
        apply()
        measureIfDirect()
    }

    /// app 现在实际怎么连
    public var inEffect: ConnectionMode {
        switch route {
        case .direct: .direct
        case .proxy: .proxy
        case .system: .system
        }
    }

    /// 选连法；还没存过 App 代理时选不了它，要先在代理服务器页存一个
    public func choose(_ mode: ConnectionMode) {
        if mode == .proxy, proxyServer == nil { return }
        saved.mode = mode
        self.mode = mode
        measureIfDirect()
    }

    /// 存下代理服务器页填的，改用 App 代理；填得不对时不存，返回给用户看的原因
    public func saveProxy(kind: ProxyKind, host: String, port: String, username: String, password: String) -> String? {
        switch ProxyInput(kind: kind, host: host, port: port, username: username, password: password) {
        case .invalid(let reason):
            return reason
        case .valid(let server):
            proxySettings.save(server)
            proxyServer = server
            choose(.proxy)
            return nil
        }
    }

    /// 同时测每个站点的每个域名，测完一个站点更新一个；正在测时不再开始
    public func checkSites() {
        if sites.values.contains(where: { if case .checking = $0 { true } else { false } }) { return }
        for site in CheckedSite.allCases { sites[site] = .checking }
        let route = probeRoute
        for site in CheckedSite.allCases {
            Task {
                var checks: [HostCheck?] = Array(repeating: nil, count: site.hosts.count)
                await withTaskGroup(of: (Int, HostCheck).self) { group in
                    for (index, host) in site.hosts.enumerated() {
                        group.addTask { (index, await self.probe.check(host, route)) }
                    }
                    for await (index, check) in group { checks[index] = check }
                }
                sites[site] = .checked(checks.compactMap { $0 })
            }
        }
    }

    /// 现在走的路：选了直连但手机设了系统代理时照系统网络；选了 App 代理但还没存过时照系统网络
    private var route: Route {
        switch mode {
        case .direct: proxied ? .system : .direct(node: nodes.inUse)
        case .proxy: proxyServer.map(Route.proxy) ?? .system
        case .system: .system
        }
    }

    /// 测连接时照现在走的路测
    private var probeRoute: ProbeRoute {
        switch connections.route {
        case .direct(let node): .direct(node: node)
        case .proxy(let server): .proxy(server)
        case .system: .system(judgeDns: !proxied, proxy: watch.httpProxy(for: NodeSeek.host))
        }
    }

    /// 算出的路交给 `Connections`
    private func apply() {
        connections.switchTo(route)
    }

    /// 正在直连时让节点测一次速：打开 app、换了网络、选了直连、手机关掉系统代理时调
    private func measureIfDirect() {
        if case .direct = route { nodes.measureIfAuto() }
    }
}
