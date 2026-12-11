import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 屏蔽的人的回复的两种显示，先不显示（和网页一样）再折叠
private let blockedReplyChoices: [BlockedReplies] = [.hidden, .folded]

private func blockedRepliesLabel(_ choice: BlockedReplies) -> String {
    switch choice {
    case .hidden: "不显示"
    case .folded: "折叠"
    }
}

/// 底部栏首页右边那一格的两种选择，先推荐阅读（默认）再邮箱
private let secondTabChoices: [SecondTab] = [.award, .mail]

private func secondTabLabel(_ choice: SecondTab) -> String {
    switch choice {
    case .award: "推荐阅读"
    case .mail: "邮箱"
    }
}

/// 第一组的小标题比别的组再往下一点，离标题栏远一些
private let topGap: CGFloat = 2

/// 通用设置：app 怎么显示、处理论坛内容的开关，按首页显示的版块（登录后才有）、显示（最后是底部栏首页右边那一格放推荐阅读还是邮箱）、过滤（屏蔽的人的回复登录后才有）、编辑分组；
/// 首页版块存在站点上，别的只存在这台手机上。focus 是设置搜索要闪一下的那一行
public struct GeneralSettingsScreen: View {
    private let forum: Forum
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var settings: Settings
    @ObservedObject private var homeSections: HomeSections
    private let focus: String?
    private let onBack: () -> Void
    @State private var toasts = ToastState()
    @State private var scrolled = false

    public init(forum: Forum, focus: String?, onBack: @escaping () -> Void) {
        self.forum = forum
        sessionStore = forum.sessionStore
        settings = forum.settings
        homeSections = forum.homeSections
        self.focus = focus
        self.onBack = onBack
    }

    public var body: some View {
        let loggedIn = sessionStore.session.user != nil
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("通用设置").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { proxy in
                VStack(spacing: 0) {
                    if loggedIn {
                        GroupTitle("首页显示的版块")
                        HomeSectionsCard(sections: homeSections.sections, onToggle: toggle, onRetry: retry)
                    }
                    GroupTitle("显示")
                    GroupCard {
                        SwitchRow("标出看过的帖子", isOn: $settings.markVisited, subtitle: "帖子列表里看过的标题换一种颜色")
                        SettingDivider()
                        SwitchRow("楼层作者的等级", isOn: $settings.showLevels)
                        SettingDivider()
                        SwitchRow("楼层签名", isOn: $settings.showSignatures)
                        SettingDivider()
                        SettingRow("底部栏") {
                            Segmented(secondTabChoices, selected: $settings.secondTab, label: { secondTabLabel($0) })
                        }
                    }
                    GroupTitle("过滤")
                    GroupCard {
                        SwitchRow("隐藏高权限帖", isOn: $settings.hideHighLevelPosts, subtitle: "阅读等级比我高的帖子不在列表里显示")
                        SettingDivider()
                        SwitchRow("不显示置顶帖", isOn: $settings.hidePinnedPosts, subtitle: "连同首页轮播的置顶一起不显示")
                        if loggedIn {
                            SettingDivider()
                            SettingRow("屏蔽的人的回复") {
                                Segmented(blockedReplyChoices, selected: $settings.blockedReplies, label: { blockedRepliesLabel($0) })
                            }
                        }
                    }
                    GroupTitle("编辑")
                    GroupCard {
                        SwitchRow("草稿", isOn: $settings.offerDrafts)
                    }
                }
                .padding(.top, topGap)
                .padding(.bottom, 16)
                .settingFocus(focus.map { SettingFocusRequest(title: $0) }, proxy: proxy)
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(toasts) }
        .task(id: sessionStore.session.user?.uid) {
            if sessionStore.session.user != nil { await forum.homeSections.ensure() }
        }
    }

    /// 拨一个分区：结果由数据层记下，站点拒绝时提示原因
    private func toggle(_ section: HomeSection) {
        Work { [toasts] error in toasts.show(.failed(error.userMessage)) }.launch { [homeSections = forum.homeSections] in
            try await homeSections.set(section.category.key, shown: !section.shown)
        }
    }

    private func retry() {
        Task { [homeSections = forum.homeSections] in await homeSections.refresh() }
    }
}

/// 首页版块的开关，一个分区一行；还不知道时转圈，取不到时写原因、点了重试
private struct HomeSectionsCard: View {
    let sections: ChosenSections
    let onToggle: (HomeSection) -> Void
    let onRetry: () -> Void

    var body: some View {
        GroupCard {
            switch sections {
            case .known(let list):
                ForEach(Array(list.enumerated()), id: \.element.category.key) { index, section in
                    if index > 0 { SettingDivider() }
                    SwitchRow(section.category.name, isOn: Binding(get: { section.shown }, set: { _ in onToggle(section) }))
                }
            case .failed(let reason):
                SettingStatus(failure: reason, retry: onRetry)
            case .unknown:
                SettingStatus(failure: nil, retry: onRetry)
            }
        }
    }
}
