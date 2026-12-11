import SeekXData
import SeekXUI
import SwiftUI

private let markSize: CGFloat = 22
private let markGlyph: CGFloat = 16

/// 一个站点上次测出来的每一步：每个域名一组，组名是域名，下面是走到的每一步，通的打绿勾、卡住的打红叉
public struct SiteCheckScreen: View {
    private let forum: Forum
    @ObservedObject private var network: NetworkConfig
    private let site: CheckedSite
    private let onBack: () -> Void
    @State private var scrolled = false

    public init(forum: Forum, site: CheckedSite, onBack: @escaping () -> Void) {
        self.forum = forum
        network = forum.network
        self.site = site
        self.onBack = onBack
    }

    public var body: some View {
        let hosts = if case .checked(let hosts) = network.sites[site] { hosts } else { [HostCheck]() }
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text(site.label).textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                VStack(spacing: 0) {
                    ForEach(hosts, id: \.host) { host in
                        HostSteps(host: host)
                    }
                }
                .padding(.bottom, 16)
            }
        }
        .background(Theme.groupedBackground)
    }
}

private struct HostSteps: View {
    let host: HostCheck

    var body: some View {
        GroupTitle(host.host)
        GroupCard {
            ForEach(Array(host.steps.enumerated()), id: \.offset) { index, step in
                if index > 0 { SettingDivider(indented: true) }
                let failed = if case .failed = step { true } else { false }
                SettingRow(step.step.title, subtitle: host.detail(step), warning: failed) {
                    StepMark(passed: !failed)
                } trailing: {
                    EmptyView()
                }
            }
        }
    }
}

/// 一步前面的圆：通了绿底白勾，没通红底白叉；占的宽度和设置行的图标一样
private struct StepMark: View {
    let passed: Bool

    var body: some View {
        Image(icon: passed ? .check : .close)
            .sized(markGlyph)
            .foregroundStyle(Theme.onAccent)
            .frame(width: markSize, height: markSize)
            .background(passed ? Theme.gained : Theme.destructive, in: Circle())
            .frame(width: settingIconSize, height: settingIconSize)
            .accessibilityLabel(passed ? "通" : "没通")
    }
}
