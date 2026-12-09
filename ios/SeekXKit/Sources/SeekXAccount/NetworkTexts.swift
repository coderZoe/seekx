import SeekXData

/* 网络配置几页上的说法 */

extension CheckedSite {
    var label: String {
        switch self {
        case .site: "NodeSeek"
        case .images: "NodeImage 图床"
        }
    }
}

extension ConnectionMode {
    /// 网络配置页上三种连法的叫法
    var title: String {
        switch self {
        case .direct: "免代理直连"
        case .proxy: "App 代理"
        case .system: "系统网络"
        }
    }

    /// "我"页网络配置那一行右边写的：app 现在实际怎么连
    var short: String {
        switch self {
        case .direct: "直连"
        case .proxy: "代理"
        case .system: "系统"
        }
    }
}

extension ProxyKind {
    var label: String {
        switch self {
        case .http: "HTTP"
        case .socks5: "SOCKS5"
        }
    }
}

extension ProxyServer {
    /// 代理服务器那一行右边写的：类型和地址
    var label: String { "\(kind.label) · \(address)" }
}

extension CheckStep {
    var title: String {
        switch self {
        case .keys: "ECH 公钥"
        case .dns: "DNS 解析"
        case .proxyConnect: "连接代理"
        case .proxyTunnel: "代理转接"
        case .tcp: "TCP 连接"
        case .tls: "TLS 握手"
        case .http: "HTTP 请求"
        }
    }

    /// 列表里说哪一步时用的短叫法
    fileprivate var short: String {
        switch self {
        case .keys: "公钥"
        case .dns: "DNS "
        case .proxyConnect: "连代理"
        case .proxyTunnel: "转接"
        case .tcp: "连接"
        case .tls: "握手"
        case .http: "请求"
        }
    }
}

/// 站点列表、节点列表里没通时右边写的：卡在哪一步、为什么；连代理那一步没通的都是连不上代理
func failureSummary(_ step: CheckStep, _ failure: CheckFailure) -> String {
    if step == .proxyConnect { return "连不上代理" }
    switch failure {
    case .polluted: return "DNS 污染"
    case .notResolved: return "DNS 解析失败"
    case .timeout: return "\(step.short)超时"
    case .reset: return "\(step.short)被重置"
    case .closed: return "\(step.short)被关闭"
    case .refused: return "连接被拒绝"
    case .unreachable: return "网络不可达"
    case .certificate: return "证书不符"
    case .proxyRefused: return "代理拒绝"
    case .proxyAuth: return "代理密码不对"
    case .noKeys: return "公钥查不到"
    case .keysRejected: return "公钥被拒"
    case .other: return "\(step.short)失败"
    }
}

extension HostCheck {
    /// 站点详情里一步的说明；直连和走 App 代理时没有 DNS 那一步，连接那一步写上连的节点或代理
    func detail(_ result: StepResult) -> String {
        if let via, result.step == .tcp || result.step == .proxyConnect { return "\(via) · \(result.detail)" }
        return result.detail
    }
}

private extension StepResult {
    var detail: String {
        switch self {
        case .keysFetched(let server, let ms): "\(server.label) · \(ms) ms"
        case .resolved(let address): address
        case .connected(_, let ms): "\(ms) ms"
        case .tunneled(let kind, let ms): "\(kind.label) · \(ms) ms"
        case .handshaken(let ms, let encrypted): encrypted ? "域名已加密 · \(ms) ms" : "\(ms) ms"
        case .answered(let ms, let status): "\(status) · \(ms) ms"
        case .failed(_, let failure): failure.detail
        }
    }
}

private extension CheckFailure {
    /// 一步没通的原因，写在这一步下面
    var detail: String {
        switch self {
        case .polluted(let address): "已污染 · \(address)"
        case .notResolved: "解析失败"
        case .timeout(let seconds): "超时（\(seconds) 秒）"
        case .reset: "被重置"
        case .refused: "被拒绝"
        case .unreachable: "网络不可达"
        case .closed: "对方关闭了连接"
        case .certificate: "证书和域名不符"
        case .proxyRefused: "代理拒绝转接"
        case .proxyAuth: "用户名或密码不对"
        case .noKeys: "\(DohServer.allCases.map(\.label).joined(separator: "、"))都没查到"
        case .keysRejected: "公钥过期，被 Cloudflare 拒绝"
        case .other: "失败"
        }
    }
}

private extension DohServer {
    /// 给 ECH 公钥的加密 DNS 的叫法
    var label: String {
        switch self {
        case .aliDns: "阿里 DNS"
        case .dnsPod: "腾讯 DNS"
        }
    }
}

/// "Cloudflare 地址"那一行右边写的，auto 是自动优选现在用的节点
func cloudflareLabel(_ choice: CloudflareChoice, auto: String) -> String {
    switch choice {
    case .auto: "自动 · \(auto)"
    case .fixed(let address): address
    }
}

extension NodeAdding {
    /// 往节点列表里加地址没加进去的原因
    var problem: String? {
        switch self {
        case .added: nil
        case .notIPv4: "不是 IPv4 地址"
        case .listed: "已经在列表里了"
        }
    }
}
