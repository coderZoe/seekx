import SeekXData
import SeekXHome
import SeekXMessages
import SeekXUI
import SwiftUI

/// 换标签时新旧两页交叠淡入淡出
private let tabFade = Animation.linear(duration: 0.2)

/// 底部栏最矮的高度
private let barHeight: CGFloat = 52

/// 主页面：底部栏和标签切换，每个标签看过以后一直留着，保留自己的滚动位置；底部栏中间一直是发帖按钮，没登录时提示先登录
struct MainTabs: View {
    let forum: Forum
    let nav: Navigator
    @State private var visited: Set<Tab> = [.home]
    @State private var toasts = ToastState()
    /// 每一格又被点了几次：首页、推荐阅读的列表回到顶部并刷新
    @State private var reselects: [Tab: Int] = [:]
    /// 首页的搜索盖着：连底部栏一起盖住
    @State private var searching = false
    @Environment(\.column) private var column

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                ForEach(Tab.allCases.filter(visited.contains), id: \.self) { tab in
                    page(tab)
                        .opacity(nav.tab == tab ? 1 : 0)
                        .allowsHitTesting(nav.tab == tab)
                        .accessibilityHidden(nav.tab != tab)
                }
            }
            .animation(tabFade, value: nav.tab)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay { ToastHost(toasts) }
            BottomBar(current: nav.tab, second: .award, unread: forum.inboxUnread) { selected in
                if selected == nav.tab {
                    reselects[selected, default: 0] += 1
                } else {
                    visited.insert(selected)
                    nav.tab = selected
                }
            } onCompose: {
                compose()
            }
            .barTextSize()
        }
        .background(Theme.surface)
        .overlay {
            if searching {
                HomeSearch(forum: forum, toasts: toasts) { post in
                    nav.open(.post(id: post.id, title: post.title, floor: nil, commentCount: post.comments), from: column)
                } onOpenProfile: { member in
                    nav.open(.profile(uid: member.uid, name: member.name), from: column)
                } onClose: {
                    withAnimation(HomeSearch.fade) { searching = false }
                }
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private func page(_ tab: Tab) -> some View {
        switch tab {
        case .home:
            HomeScreen(forum: forum, toasts: toasts, reselected: reselects[.home, default: 0]) {
                withAnimation(HomeSearch.fade) { searching = true }
            } onOpenPost: { post in
                nav.open(.post(id: post.id, title: post.title, floor: nil, commentCount: post.comments), from: column)
            }
        case .award:
            AwardScreen(forum: forum, toasts: toasts, reselected: reselects[.award, default: 0]) { post in
                nav.open(.post(id: post.id, title: post.title, floor: nil, commentCount: post.comments), from: column)
            }
        case .messages:
            MessagesScreen(forum: forum) {
                nav.open(.login(uid: forum.login.session.account?.uid, note: nil), from: column)
            } onOpenNotices: { tab in
                nav.open(.notices(tab), from: column)
            } onOpenChat: { uid, name in
                nav.open(.chat(uid: uid, name: name), from: column)
            } onFindMembers: {
                nav.open(.memberSearch, from: column)
            }
        default: Placeholder(text: "\(tab.label)之后做")
        }
    }

    /// 点了发帖：登录着就打开发帖页，登录已失效或没登录时提示
    private func compose() {
        switch forum.login.session {
        case .loggedIn: toasts.show(.hint("发帖页之后做"))
        case .expired: toasts.show(.hint(SessionState.expiredMessage))
        case .loggedOut: toasts.show(.hint("登录后才能发帖"))
        }
    }
}

/// 底部栏，second 是首页右边那一格，unread 是"消息"角标上的数；中间的发帖按钮登没登录都在，样子不变
private struct BottomBar: View {
    let current: Tab
    let second: Tab
    let unread: Int
    let onSelect: (Tab) -> Void
    let onCompose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 0) {
            item(.home)
            item(second)
            Button(action: onCompose) {
                Image(icon: .add)
                    .foregroundStyle(Theme.onPrimary)
                    .frame(width: 52, height: 36)
                    .background(Theme.primary, in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.fade)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("发帖")
            .accessibilityShowsLargeContentViewer {
                Label { Text("发帖") } icon: { Image(icon: .add) }
            }
            item(.messages, unread: unread)
            item(.account)
        }
        .background(Theme.surface, ignoresSafeAreaEdges: .bottom)
    }

    private func item(_ tab: Tab, unread: Int = 0) -> some View {
        let selected = tab == current
        return Button { onSelect(tab) } label: {
            Text(tab.label)
                .textStyle(.titleLarge)
                .fontWeight(selected ? .bold : .regular)
                .foregroundStyle(selected ? Theme.onSurface : Theme.unselected)
                .unreadBadge(unread)
                // 上下留出角标伸出去的高度，字放大时底部栏跟着长高，角标不会被切掉
                .padding(.vertical, UnreadBadge.overhang(typeSize))
                .frame(maxWidth: .infinity, minHeight: barHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityShowsLargeContentViewer()
    }
}

/// 还没做的页面
struct Placeholder: View {
    let text: String

    var body: some View {
        Text(text)
            .textStyle(.bodyMedium)
            .foregroundStyle(Theme.onSurfaceVariant)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.surface)
    }
}
