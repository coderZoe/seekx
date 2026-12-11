import SeekXData
import SeekXUI
import SwiftUI

/// 快捷功能：一张卡，能用的一项一行
public struct QuickToolsScreen: View {
    private let forum: Forum
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var settings: Settings
    private let onBack: () -> Void
    private let onOpen: (QuickTool) -> Void
    @State private var scrolled = false

    public init(forum: Forum, onBack: @escaping () -> Void, onOpen: @escaping (QuickTool) -> Void) {
        self.forum = forum
        sessionStore = forum.sessionStore
        settings = forum.settings
        self.onBack = onBack
        self.onOpen = onOpen
    }

    public var body: some View {
        let tools = QuickTool.available(loggedIn: sessionStore.session.user != nil, secondTab: settings.secondTab)
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("快捷功能").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                if !tools.isEmpty {
                    GroupCard {
                        ForEach(Array(tools.enumerated()), id: \.element) { index, tool in
                            if index > 0 { SettingDivider(indented: true) }
                            ValueRow(tool.title, value: nil, action: { onOpen(tool) }) { LineIcon(tool.icon) }
                        }
                    }
                    .padding(.top, 12)
                }
            }
        }
        .background(Theme.groupedBackground)
    }
}
