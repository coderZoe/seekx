import SeekXData
import SeekXUI
import SwiftUI

/// 第一张卡离标题栏多远，和 Telegram、邮箱这些设置页一样
private let topGap: CGFloat = 12
private let bannerRadius: CGFloat = 16
private let bannerIcon: CGFloat = 24
private let spinnerSize: CGFloat = 18

/// 网络配置：选了直连、手机又设了系统代理时最上面一条提示；三种连法（免代理直连、App 代理、系统网络）选一种，选中的打勾，正在直连时直连下面写"正在直连"，
/// 还没存过 App 代理时点它先去代理服务器页；选了直连时下面是 Cloudflare 地址，选了 App 代理时是代理服务器；
/// 每个站点一行写它的域名，测完右边写用时或卡在哪，点进去看每一步；最下面测试连接（几个站点同时测）。focus 是设置搜索点进来时要闪的那一行
public struct NetworkScreen: View {
    @ObservedObject private var network: NetworkConfig
    private let focus: String?
    private let onBack: () -> Void
    private let onOpen: (AccountEntry) -> Void
    @State private var scrolled = false
    /// 这一页自己没有提示，放着它显示 app 最外层的（代理服务器页保存后的"已保存"）
    @State private var toasts = ToastState()

    public init(forum: Forum, focus: String?, onBack: @escaping () -> Void, onOpen: @escaping (AccountEntry) -> Void) {
        network = forum.network
        self.focus = focus
        self.onBack = onBack
        self.onOpen = onOpen
    }

    public var body: some View {
        let checking = network.sites.values.contains { if case .checking = $0 { true } else { false } }
        let checked = network.sites.values.contains { if case .checked = $0 { true } else { false } }
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("网络配置").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { proxy in
                VStack(spacing: 0) {
                    if network.mode == .direct, network.proxied {
                        ProxyBanner().padding(.top, 8).padding(.bottom, groupCardGap)
                    } else {
                        Spacer().frame(height: topGap)
                    }
                    GroupCard {
                        ForEach(Array(ConnectionMode.allCases.enumerated()), id: \.element) { index, option in
                            if index > 0 { SettingDivider() }
                            ChoiceRow(
                                title: option.title,
                                subtitle: option == .direct && network.inEffect == .direct ? "正在直连" : nil,
                                chosen: option == network.mode
                            ) {
                                if option == .proxy, network.proxyServer == nil { onOpen(.proxyServer) } else { network.choose(option) }
                            }
                        }
                    }
                    if network.mode == .direct {
                        GroupCard {
                            NodesRow(nodes: network.nodes) { onOpen(.cloudflare) }
                        }
                        .padding(.top, groupCardGap)
                    } else if network.mode == .proxy, let server = network.proxyServer {
                        GroupCard {
                            ValueRow("代理服务器", value: server.label, action: { onOpen(.proxyServer) })
                        }
                        .padding(.top, groupCardGap)
                    }
                    GroupCard {
                        ForEach(CheckedSite.allCases, id: \.self) { site in
                            SiteRow(site: site, status: network.sites[site] ?? .untested) { onOpen(.siteCheck(site)) }
                            SettingDivider()
                        }
                        ActionRow(checking ? "正在测试…" : checked ? "重新测试" : "测试连接", color: Theme.primary, enabled: !checking, action: network.checkSites)
                    }
                    .padding(.top, groupCardGap)
                }
                .padding(.bottom, 16)
                .settingFocus(focus.map { SettingFocusRequest(title: $0) }, proxy: proxy)
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(toasts) }
    }
}

/// 直连用哪个节点。单独盯着节点：测速时只有这一行跟着重画
private struct NodesRow: View {
    @ObservedObject var nodes: CloudflareNodes
    let action: () -> Void

    var body: some View {
        ValueRow("Cloudflare 地址", value: cloudflareLabel(nodes.choice, auto: nodes.auto), action: action)
    }
}

/// 网络配置几页里能选的一行：选中的右边打勾
struct ChoiceRow: View {
    let title: String
    var subtitle: String?
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SettingRow(title, subtitle: subtitle) {
                if chosen { ChosenMark() }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// 选中的那一行右边的勾
struct ChosenMark: View {
    var body: some View {
        Image(icon: .check).foregroundStyle(Theme.primary).accessibilityHidden(true)
    }
}

/// 选了直连、手机又设了系统代理时最上面的一条
private struct ProxyBanner: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(decorative: "vpnLock", bundle: .module).sized(bannerIcon).foregroundStyle(Theme.onNoticeTile)
            VStack(alignment: .leading, spacing: 2) {
                Text("检测到代理").textStyle(.bodyLarge).fontWeight(.semibold).foregroundStyle(Theme.onNoticeTile)
                Text("直连暂停，请求经系统代理发出").textStyle(.bodySmall).foregroundStyle(Theme.onNoticeTileVariant)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Theme.noticeTile, in: RoundedRectangle(cornerRadius: bannerRadius))
        .accessibilityElement(children: .combine)
        .padding(.horizontal, groupCardMargin)
        .pageWidth()
    }
}

/// 一个站点：名字和域名（一个域名一行）；测着时右边转圈，测完写用时或卡在哪，能点进去看每一步
private struct SiteRow: View {
    let site: CheckedSite
    let status: SiteStatus
    let onOpen: () -> Void

    var body: some View {
        if case .checked = status {
            Button(action: onOpen) { row.contentShape(Rectangle()) }
                .buttonStyle(.highlight)
                .foregroundStyle(Theme.onSurface)
        } else {
            row
        }
    }

    private var row: some View {
        SettingRow(site.label, subtitle: site.hosts.joined(separator: "\n")) {
            switch status {
            case .untested:
                EmptyView()
            case .checking:
                ArcSpinner(size: spinnerSize)
            case .checked:
                if let failure = status.failure {
                    Text(failureSummary(failure.step, failure.failure)).textStyle(.bodyMedium).foregroundStyle(Theme.destructive)
                } else {
                    Text(verbatim: "\(status.ms) ms").textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant)
                }
                Image(icon: .arrowRight).foregroundStyle(Theme.outline)
            }
        }
    }
}
