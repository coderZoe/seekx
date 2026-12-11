import Foundation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 开发者在 NodeSeek 上的账号，"问题反馈"进和开发者的私信
private let developerUid = 53104
private let developerName = "coderZoe"

private let sourceUrl = "https://github.com/coderZoe/seekx"
private let copyright = "© 2026 coderZoe"

/// 标志的大小，宽高比照 `SeekXLogo` 的 132:156
private let logoWidth: CGFloat = 96
private let logoHeight: CGFloat = 113

/// 关于页（照小红书的"关于小红书"）：会转的标志、名字、版本和 SeekX 自己的几项在一张卡上，下面一张隐私政策和开源许可，页脚写开源的第三方客户端和版权。
/// 问题反馈是和开发者的私信，私信要登录，没登录时不显示。检查更新、鼓励一下要 app 在 App Store 上有自己的页面，上架以后再加
public struct AboutScreen: View {
    private let forum: Forum
    @ObservedObject private var sessionStore: SessionStore
    private let focus: String?
    private let onBack: () -> Void
    private let onOpenChat: (_ uid: Int, _ name: String) -> Void
    private let onOpen: (AccountEntry) -> Void
    @State private var toasts = ToastState()
    @Environment(\.openURL) private var openURL

    public init(
        forum: Forum,
        focus: String?,
        onBack: @escaping () -> Void,
        onOpenChat: @escaping (_ uid: Int, _ name: String) -> Void,
        onOpen: @escaping (AccountEntry) -> Void
    ) {
        self.forum = forum
        sessionStore = forum.sessionStore
        self.focus = focus
        self.onBack = onBack
        self.onOpenChat = onOpenChat
        self.onOpen = onOpen
    }

    public var body: some View {
        IntroPage(title: "关于", toasts: toasts, focus: focus, onBack: onBack) {
            IntroCard {
                SeekXLogo().frame(width: logoWidth, height: logoHeight)
                IntroName(text: "SeekX")
                IntroCaption(text: "v\(Self.version) (\(Self.build))")
            } rows: {
                if sessionStore.session.user != nil {
                    ValueRow("问题反馈", value: nil, action: { onOpenChat(developerUid, developerName) })
                    SettingDivider()
                }
                ValueRow("源码仓库", value: nil, action: { openURL.outside(sourceUrl, toasts: toasts) })
                SettingDivider()
                ValueRow("关于 NodeSeek", value: nil, action: { onOpen(.aboutNodeSeek) })
            }
            GroupCard {
                ValueRow("隐私政策", value: nil, action: { onOpen(.privacy) })
                SettingDivider()
                ValueRow("开源许可", value: nil, action: { onOpen(.licenses) })
            }
            .padding(.bottom, groupCardGap)
        }
    }

    private static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }
    private static var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "" }
}

/// 关于页和关于 NodeSeek 页的样子：卡片从上往下排，页脚跟在最后一张卡片下面；focus 是设置搜索要闪一下的那一行
struct IntroPage<Content: View>: View {
    let title: String
    let toasts: ToastState
    var focus: String?
    let onBack: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var scrolled = false

    var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text(title).textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { proxy in
                VStack(spacing: 0) {
                    content()
                    IntroFooter()
                }
                .padding(.top, groupCardGap)
                .settingFocus(focus.map { SettingFocusRequest(title: $0) }, proxy: proxy)
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(toasts) }
    }
}

/// 顶上的那张卡：hero 是居中的图标、名字和一行小字，和下面的条目隔一条细线
struct IntroCard<Hero: View, Rows: View>: View {
    @ViewBuilder let hero: () -> Hero
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        GroupCard {
            VStack(spacing: 0) { hero() }
                .frame(maxWidth: .infinity)
                .padding(.top, 30)
                .padding(.bottom, 26)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            rows()
        }
        .padding(.bottom, groupCardGap)
    }
}

struct IntroName: View {
    let text: String

    var body: some View {
        Text(text).textStyle(.headlineSmall).fontWeight(.semibold).foregroundStyle(Theme.onSurface).padding(.top, 10)
    }
}

struct IntroCaption: View {
    let text: String

    var body: some View {
        Text(text).textStyle(.bodyMedium).foregroundStyle(Theme.outline).padding(.top, 4)
    }
}

private struct IntroFooter: View {
    var body: some View {
        Text("开源的 NodeSeek 第三方客户端\n\(copyright)")
            .textStyle(.bodySmall)
            .foregroundStyle(Theme.outline)
            .multilineTextAlignment(.center)
            .padding(.top, 8)
            .padding(.bottom, 22)
            .padding(.horizontal, 16)
    }
}
