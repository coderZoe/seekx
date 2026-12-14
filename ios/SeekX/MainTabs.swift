import SeekXAccount
import SeekXData
import SeekXHome
import SeekXMessages
import SeekXNewPost
import SeekXUI
import SwiftUI

/// 换标签时新旧两页交叠淡入淡出
private let tabFade = Animation.linear(duration: 0.2)

/// 底部栏最矮的高度
private let barHeight: CGFloat = 52

/// 主页面：底部栏和标签切换，每个标签看过以后一直留着，保留自己的滚动位置；首页右边那一格按设置放推荐阅读或邮箱；底部栏中间一直是发帖按钮，没登录时提示先登录
struct MainTabs: View {
    let forum: Forum
    @ObservedObject var nav: Navigator
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var settings: Settings
    @ObservedObject private var inbox: InboxSummary
    @State private var visited: Set<Tab> = [.home]
    @State private var toasts = ToastState()
    /// 每一格又被点了几次：首页、推荐阅读的列表回到顶部并刷新
    @State private var reselects: [Tab: Int] = [:]
    /// 首页的搜索盖着：连底部栏一起盖住
    @State private var searching = false
    /// "我"页的设置搜索盖着，同样连底部栏一起盖住；从结果打开别的页再回来时，框里的字和结果还在
    @State private var searchingSettings = false
    @State private var settingsQuery = ""
    /// 设置搜索要"我"页上闪一下的那一行
    @State private var meFocus: SettingFocusRequest?
    /// 首页正在看的分区，"全部"时为 nil；在首页点发帖时先选好它
    @State private var homeCategory: String?
    /// 开着的发帖页
    @State private var composing: Composing?
    @Environment(\.column) private var column

    init(forum: Forum, nav: Navigator) {
        self.forum = forum
        self.nav = nav
        sessionStore = forum.sessionStore
        settings = forum.settings
        inbox = forum.inboxSummary
    }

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
            // 提示显示在底部栏上面；首页搜索盖着时改由它显示
            .overlay { if !searching { ToastHost(toasts) } }
            BottomBar(current: nav.tab, second: settings.secondTab, unread: inbox.unread) { selected in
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
        // 搜索层盖着时，下面的页面和底部栏读屏也摸不到
        .accessibilityHidden(searching || searchingSettings)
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
        .overlay {
            if searchingSettings {
                SettingsSearch(forum: forum, query: $settingsQuery, onOpen: open) { title in
                    closeSettingsSearch()
                    meFocus = SettingFocusRequest(title: title, round: (meFocus?.round ?? 0) + 1)
                } onClose: {
                    closeSettingsSearch()
                }
                .transition(.opacity)
            }
        }
        .risingPage(item: $composing) { request in
            NewPostScreen(forum: forum, category: request.category) { postId, title in
                nav.open(.post(id: postId, title: title, floor: nil, commentCount: 0), from: column)
            }
        }
    }

    private func closeSettingsSearch() {
        withAnimation(SettingsSearch.fade) { searchingSettings = false }
        settingsQuery = ""
    }

    /// "我"页上的入口和设置搜索打开的页
    private func open(_ entry: AccountEntry) {
        nav.open(.account(entry), from: column)
    }

    @ViewBuilder
    private func page(_ tab: Tab) -> some View {
        switch tab {
        case .home:
            HomeScreen(forum: forum, toasts: toasts, reselected: reselects[.home, default: 0], onCategory: { homeCategory = $0 }) {
                withAnimation(HomeSearch.fade) { searching = true }
            } onOpenPost: { post in
                nav.open(.post(id: post.id, title: post.title, floor: nil, commentCount: post.comments), from: column)
            }
        case .second:
            switch settings.secondTab {
            case .award:
                AwardScreen(forum: forum, toasts: toasts, reselected: reselects[.second, default: 0]) { post in
                    nav.open(.post(id: post.id, title: post.title, floor: nil, commentCount: post.comments), from: column)
                }
            case .mail:
                Placeholder(text: "邮箱之后做")
            }
        case .messages:
            MessagesScreen(forum: forum, active: nav.tab == .messages) {
                nav.open(.login(uid: sessionStore.session.account?.uid, note: nil), from: column)
            } onOpenNotices: { tab in
                nav.open(.notices(tab), from: column)
            } onOpenChat: { uid, name in
                nav.open(.chat(uid: uid, name: name), from: column)
            } onFindMembers: {
                nav.open(.memberSearch, from: column)
            }
        case .account:
            AccountScreen(forum: forum, toasts: toasts, active: nav.tab == .account, focus: meFocus, onOpen: open) { uid, note in
                nav.open(.login(uid: uid, note: note), from: column)
            } onOpenProfile: { uid, name in
                nav.open(.profile(uid: uid, name: name), from: column)
            } onSearch: {
                withAnimation(SettingsSearch.fade) { searchingSettings = true }
            }
        }
    }

    /// 点了发帖：登录着就打开发帖页，登录已失效或没登录时提示
    private func compose() {
        switch sessionStore.session {
        case .loggedIn: composing = Composing(category: nav.tab == .home ? homeCategory : nil)
        case .expired: toasts.show(.hint(SessionState.expiredMessage))
        case .loggedOut: toasts.show(.hint("登录后才能发帖"))
        }
    }
}

/// 一次发帖：category 是先选好的板块
private struct Composing: Identifiable {
    let id = UUID()
    let category: String?
}

/// 底部栏，second 是首页右边那一格放什么，unread 是"消息"角标上的数；中间的发帖按钮登没登录都在，样子不变
private struct BottomBar: View {
    let current: Tab
    let second: SecondTab
    let unread: Int
    let onSelect: (Tab) -> Void
    let onCompose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 0) {
            item(.home)
            item(.second)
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
            Text(label(tab))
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

    private func label(_ tab: Tab) -> String {
        switch tab {
        case .home: "首页"
        case .second:
            switch second {
            case .award: "推荐"
            case .mail: "邮箱"
            }
        case .messages: "消息"
        case .account: "我"
        }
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
