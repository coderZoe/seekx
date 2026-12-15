import SeekXAccount
import SeekXData
import SeekXHome
import SeekXImageHost
import SeekXLottery
import SeekXMessages
import SeekXPost
import SeekXProfile
import SeekXUI
import SwiftUI

/// 分两栏时左栏占整个宽度的几成，最窄 320、最宽 400：11 英寸横屏 400、竖屏 320，和手机竖屏差不多宽
private let listShare: CGFloat = 0.34
private let listWidthRange: ClosedRange<CGFloat> = 320...400

/// app 的最外层：iPhone 和变窄的 iPad 是一栏，主页面上压着打开的页面；iPad 宽的时候分两栏，左栏是主页面，打开的页面都在右栏。
/// 正在跑的人机验证页挂在最底下，要用户点时盖在上面
struct AppRoot: View {
    let forum: Forum
    @ObservedObject private var notifications: MessageNotifications
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var settings: Settings
    @ObservedObject private var images: SiteImages
    @StateObject private var nav = Navigator()
    /// 不属于哪一页的提示，只交给最前面的那一页显示：没有打开的页面时是主页面，不然是最上面那一页（分两栏时是右栏最上面那一页）
    @State private var appToasts = ToastState()
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase

    init(forum: Forum, notifications: MessageNotifications) {
        self.forum = forum
        self.notifications = notifications
        sessionStore = forum.sessionStore
        settings = forum.settings
        images = forum.images
    }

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
        // 用户卡片盖在所有页面上面，放在取图这些设置里面，卡片里照样能取图
        .modal(item: $nav.card) { target in
            UserCard(forum: forum, uid: target.uid, name: target.name, anchor: target.anchor) { uid, name in
                nav.card = nil
                nav.open(.profile(uid: uid, name: name), from: target.column)
            } onMessage: { uid, name in
                nav.card = nil
                nav.open(.chat(uid: uid, name: name), from: target.column)
            }
        }
        .foregroundStyle(Theme.onSurface)
        .environment(\.siteImage) { [images = forum.images] in
            await images.image($0, maxPixelWidth: $1).map { LoadedImage(still: $0.still, animation: $0.animation) }
        }
        .environment(\.siteImageFile) { [images = forum.images] in await images.original($0) }
        .environment(\.siteImageVersions, images.versions)
        .onAppear { nav.split = sizeClass == .regular }
        .onChange(of: sizeClass) { nav.split = $0 == .regular }
        // 换了账号（登录、退出、切换）时，旧账号下打开的页面和用户卡片都关掉：手机上换账号时本来就没有打开的页面，分两栏时右栏可能还开着
        .onChange(of: sessionStore.session.account?.uid) { _ in nav.closeAll() }
        // 登录着的账号刚失效时提示一声
        .task {
            for await _ in forum.login.expirations() { appToasts.show(.hint(SessionState.expiredMessage)) }
        }
        .windowStyle(settings.appearance.interfaceStyle)
        // app 在前台时定时查未读数，退到后台就停
        .task(id: scenePhase == .active) {
            if scenePhase == .active { await forum.unread.watch() }
        }
        .messageNotifications(notifications, forum: forum)
        .onAppear { openNotification(notifications.opened) }
        .onChange(of: notifications.opened, perform: openNotification)
    }

    /// 一栏：主页面上压着打开的页面
    private var stacked: some View {
        NavigationStack(path: $nav.path) {
            MainTabs(forum: forum, nav: nav)
                .environment(\.appToasts, nav.path.isEmpty ? appToasts : nil)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Route.self) { RoutePage(route: $0, forum: forum, nav: nav, appToasts: appToasts) }
        }
        .environment(\.column, .list)
    }

    /// 两栏：左栏是主页面，右栏是打开的页面，没打开时空着
    private var split: some View {
        GeometryReader { proxy in
            let listWidth = min(max(proxy.size.width * listShare, listWidthRange.lowerBound), listWidthRange.upperBound)
            HStack(spacing: 0) {
                MainTabs(forum: forum, nav: nav)
                    .environment(\.appToasts, nav.path.isEmpty ? appToasts : nil)
                    .frame(width: listWidth)
                    .environment(\.column, .list)
                Rectangle().fill(Theme.hairline).frame(width: 1).ignoresSafeArea()
                NavigationStack(path: $nav.path) {
                    Rectangle().fill(Theme.surface).ignoresSafeArea()
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(for: Route.self) { RoutePage(route: $0, forum: forum, nav: nav, appToasts: appToasts) }
                }
                .environment(\.column, .detail)
            }
        }
    }

    /// 点开了系统通知：回到主页面的消息页，打开那一种通知列表或那个人的私信
    private func openNotification(_ target: NotificationTarget?) {
        guard let target else { return }
        nav.closeAll()
        nav.tab = .messages
        switch target {
        case .notices(let tab): nav.open(.notices(tab), from: .list)
        case .chat(let uid, let name): nav.open(.chat(uid: uid, name: name), from: .list)
        case .messages: break
        }
        notifications.handled()
    }
}

/// 压在主页面上的一页；从这一页再打开的页面开在它所在的那一栏，在最上面时显示 app 最外层的提示
private struct RoutePage: View {
    let route: Route
    let forum: Forum
    @ObservedObject var nav: Navigator
    let appToasts: ToastState
    @Environment(\.column) private var column

    var body: some View {
        Group {
            switch route {
            case .login(let uid, let note):
                LoginScreen(forum: forum, uid: uid, note: note) { nav.close() }
            case .post(let id, let title, let floor, let commentCount):
                PostScreen(forum: forum, postId: id, title: title, floor: floor, commentCount: commentCount) {
                    nav.close()
                } onOpenPost: { postId, floor in
                    nav.open(.post(id: postId, title: nil, floor: floor, commentCount: nil), from: column)
                } onOpenUser: { uid, name, anchor in
                    nav.openUser(uid, name, anchor: anchor, from: column)
                } onOpenChat: { uid in
                    nav.open(.chat(uid: uid, name: nil), from: column)
                } onOpenLottery: { draw in
                    nav.open(.lottery(draw), from: column)
                }
            case .profile(let uid, let name):
                ProfileScreen(forum: forum, uid: uid, name: name) {
                    nav.close()
                } onOpenPost: { postId, title, floor in
                    nav.open(.post(id: postId, title: title, floor: floor, commentCount: nil), from: column)
                } onOpenProfile: { uid, name in
                    nav.open(.profile(uid: uid, name: name), from: column)
                } onMessage: { uid, name in
                    nav.open(.chat(uid: uid, name: name), from: column)
                } onOpenFollows: { tab in
                    nav.open(.follows(tab), from: column)
                } onOpenCoins: {
                    nav.open(.account(.coinRecords), from: column)
                } onOpenStardust: {
                    nav.open(.account(.stardustRecords), from: column)
                } onEditProfile: {
                    nav.open(.account(.editProfile), from: column)
                } onOpenLottery: { draw in
                    nav.open(.lottery(draw), from: column)
                }
            case .follows(let tab):
                FollowListScreen(forum: forum, tab: tab) {
                    nav.close()
                } onOpenProfile: { uid, name in
                    nav.open(.profile(uid: uid, name: name), from: column)
                }
            case .notices(let tab):
                NoticeScreen(forum: forum, tab: tab) {
                    nav.close()
                } onOpenPost: { postId, title, floor in
                    nav.open(.post(id: postId, title: title, floor: floor, commentCount: nil), from: column)
                } onOpenUser: { uid, name, anchor in
                    nav.openUser(uid, name, anchor: anchor, from: column)
                } onOpenChat: { uid in
                    nav.open(.chat(uid: uid, name: nil), from: column)
                } onOpenLottery: { draw in
                    nav.open(.lottery(draw), from: column)
                }
            case .chat(let uid, let name):
                ChatScreen(forum: forum, uid: uid, name: name) {
                    nav.close()
                } onOpenPost: { postId, floor in
                    nav.open(.post(id: postId, title: nil, floor: floor, commentCount: nil), from: column)
                } onOpenChat: { other in
                    nav.open(.chat(uid: other, name: nil), from: column)
                } onOpenProfile: { uid, name in
                    nav.open(.profile(uid: uid, name: name), from: column)
                } onLogin: {
                    nav.open(.login(uid: forum.sessionStore.session.account?.uid, note: nil), from: column)
                } onOpenLottery: { draw in
                    nav.open(.lottery(draw), from: column)
                }
            case .lottery(let draw):
                LotteryScreen(forum: forum, draw: draw) {
                    nav.close()
                } onOpenPost: { postId, floor in
                    nav.open(.post(id: postId, title: nil, floor: floor, commentCount: nil), from: column)
                }
            case .memberSearch:
                MemberSearchScreen(forum: forum) {
                    nav.close()
                } onOpenProfile: { uid, name in
                    nav.open(.profile(uid: uid, name: name), from: column)
                }
            case .account(let entry):
                AccountPage(entry: entry, forum: forum, nav: nav)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .environment(\.appToasts, route == nav.path.last ? appToasts : nil)
    }
}

/// "我"页上的入口和设置搜索打开的那一页
private struct AccountPage: View {
    let entry: AccountEntry
    let forum: Forum
    let nav: Navigator
    @Environment(\.column) private var column

    var body: some View {
        switch entry {
        case .checkIn(let focus):
            CheckInScreen(forum: forum, focus: focus) {
                nav.close()
            } onOpenProfile: { uid, name in
                nav.open(.profile(uid: uid, name: name), from: column)
            }
        case .history:
            HistoryScreen(forum: forum) {
                nav.close()
            } onOpenPost: { postId, title in
                nav.open(.post(id: postId, title: title, floor: nil, commentCount: nil), from: column)
            }
        case .coinRecords:
            CoinRecordsScreen(forum: forum) { nav.close() }
        case .stardustRecords:
            StardustRecordsScreen(forum: forum) {
                nav.close()
            } onOpenUser: { uid, name, anchor in
                nav.openUser(uid, name, anchor: anchor, from: column)
            }
        case .generalSettings(let focus):
            GeneralSettingsScreen(forum: forum, focus: focus) { nav.close() }
        case .security:
            AccountSecurityScreen(forum: forum) {
                nav.close()
            } onOpen: { entry in
                nav.open(.account(entry), from: column)
            }
        case .changePassword:
            ChangePasswordScreen(forum: forum) { nav.close() }
        case .twoFactor:
            TwoFactorScreen(forum: forum) { nav.close() }
        case .email:
            EmailScreen(forum: forum) { nav.close() }
        case .telegram:
            TelegramScreen(forum: forum) { nav.close() }
        case .signInHistory:
            SignInHistoryScreen(forum: forum) { nav.close() }
        case .about(let focus):
            AboutScreen(forum: forum, focus: focus) {
                nav.close()
            } onOpenChat: { uid, name in
                nav.open(.chat(uid: uid, name: name), from: column)
            } onOpen: { entry in
                nav.open(.account(entry), from: column)
            }
        case .aboutNodeSeek:
            AboutNodeSeekScreen {
                nav.close()
            } onOpenPost: { postId in
                nav.open(.post(id: postId, title: nil, floor: nil, commentCount: nil), from: column)
            }
        case .privacy:
            PrivacyScreen { nav.close() }
        case .licenses:
            LicensesScreen {
                nav.close()
            } onOpen: { name in
                nav.open(.account(.license(name)), from: column)
            }
        case .license(let name):
            LicenseScreen(name: name) { nav.close() }
        case .collections:
            CollectionsScreen(forum: forum) {
                nav.close()
            } onOpenPost: { postId, title in
                nav.open(.post(id: postId, title: title, floor: nil, commentCount: nil), from: column)
            }
        case .blocks:
            BlocksScreen(forum: forum) {
                nav.close()
            } onAdd: {
                nav.open(.account(.blockSearch), from: column)
            } onOpenProfile: { uid, name in
                nav.open(.profile(uid: uid, name: name), from: column)
            } onOpenPost: { postId, title in
                nav.open(.post(id: postId, title: title, floor: nil, commentCount: nil), from: column)
            }
        case .blockSearch:
            BlockSearchScreen(forum: forum) {
                nav.close()
            } onOpenProfile: { uid, name in
                nav.open(.profile(uid: uid, name: name), from: column)
            }
        case .quickTools:
            QuickToolsScreen(forum: forum) {
                nav.close()
            } onOpen: { tool in
                nav.open(.account(.tool(tool)), from: column)
            }
        case .tool(.award):
            AwardScreen(forum: forum) {
                nav.close()
            } onOpenPost: { post in
                nav.open(.post(id: post.id, title: post.title, floor: nil, commentCount: post.comments), from: column)
            }
        case .tool(.rulings):
            RulingsScreen(forum: forum) {
                nav.close()
            } onOpenUser: { uid, name, anchor in
                nav.openUser(uid, name, anchor: anchor, from: column)
            } onOpenPost: { postId, floor in
                nav.open(.post(id: postId, title: nil, floor: floor, commentCount: nil), from: column)
            }
        case .tool(.lottery):
            LotteryMakerScreen { nav.close() }
        case .tool(.imageHost):
            ImageHostScreen(forum: forum) { nav.close() }
        case .tool(.invite):
            InviteScreen(forum: forum) { nav.close() }
        case .tool(.providers):
            ProvidersScreen(forum: forum) {
                nav.close()
            } onOpenProfile: { uid, name in
                nav.open(.profile(uid: uid, name: name), from: column)
            } onOpenPost: { postId, floor in
                nav.open(.post(id: postId, title: nil, floor: floor, commentCount: nil), from: column)
            }
        case .tool(.friends):
            FriendsScreen(forum: forum) {
                nav.close()
            } onOpenProfile: { uid, name in
                nav.open(.profile(uid: uid, name: name), from: column)
            } onOpenPost: { postId, floor in
                nav.open(.post(id: postId, title: nil, floor: floor, commentCount: nil), from: column)
            }
        case .notifications(let focus):
            NotificationSettingsScreen(forum: forum, focus: focus) {
                nav.close()
            } onOpenTelegram: {
                nav.open(.account(.telegram), from: column)
            }
        case .editProfile:
            EditProfileScreen(forum: forum) { nav.close() }
        case .network(let focus):
            NetworkScreen(forum: forum, focus: focus) {
                nav.close()
            } onOpen: { entry in
                nav.open(.account(entry), from: column)
            }
        case .cloudflare:
            CloudflareScreen(forum: forum) { nav.close() }
        case .proxyServer:
            ProxyServerScreen(forum: forum) { nav.close() }
        case .siteCheck(let site):
            SiteCheckScreen(forum: forum, site: site) { nav.close() }
        }
    }
}

private extension Appearance {
    /// 设在窗口上的深浅模式，跟着手机时是 `.unspecified`
    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
}
