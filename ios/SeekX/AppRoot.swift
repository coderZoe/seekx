import SeekXAccount
import SeekXData
import SeekXUI
import SwiftUI

/// 分两栏时左栏占整个宽度的几成，最窄 320、最宽 400：11 英寸横屏 400、竖屏 320，和手机竖屏差不多宽
private let listShare: CGFloat = 0.34
private let listWidthRange: ClosedRange<CGFloat> = 320...400

/// app 的最外层：iPhone 和变窄的 iPad 是一栏，主页面上压着打开的页面；iPad 宽的时候分两栏，左栏是主页面，打开的页面都在右栏。
/// 正在跑的人机验证页挂在最底下，要用户点时盖在上面
struct AppRoot: View {
    @State private var forum = Forum()
    @State private var nav = Navigator()
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        ZStack {
            VerificationHost(forum.verification)
            Group {
                if sizeClass == .regular {
                    split
                } else {
                    stacked
                }
            }
            .background(Theme.surface)
        }
        .foregroundStyle(Theme.onSurface)
        .environment(\.siteImage) { [images = forum.images] in await images.image($0) }
        .onChange(of: sizeClass, initial: true) { _, size in nav.split = size == .regular }
    }

    /// 一栏：主页面上压着打开的页面
    private var stacked: some View {
        NavigationStack(path: $nav.path) {
            MainTabs(forum: forum, nav: nav)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Route.self) { page($0) }
        }
        .environment(\.column, .list)
    }

    /// 两栏：左栏是主页面，右栏是打开的页面，没打开时空着
    private var split: some View {
        GeometryReader { proxy in
            let listWidth = min(max(proxy.size.width * listShare, listWidthRange.lowerBound), listWidthRange.upperBound)
            HStack(spacing: 0) {
                MainTabs(forum: forum, nav: nav)
                    .frame(width: listWidth)
                    .environment(\.column, .list)
                Rectangle().fill(Theme.hairline).frame(width: 1).ignoresSafeArea()
                NavigationStack(path: $nav.path) {
                    Rectangle().fill(Theme.surface).ignoresSafeArea()
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(for: Route.self) { page($0) }
                }
                .environment(\.column, .detail)
            }
        }
    }

    @ViewBuilder
    private func page(_ route: Route) -> some View {
        Group {
            switch route {
            case .login(let uid, let note): LoginScreen(forum: forum, uid: uid, note: note) { nav.close() }
            case .post(_, let title, _): Placeholder(text: title ?? "帖子")
            case .profile(let uid, let name): Placeholder(text: name ?? "用户 \(uid)")
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
