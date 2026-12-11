import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 顶栏（搜索设置、更多）比别的根页的顶栏矮一点，头像离状态栏不至于太远
private let meBarHeight: CGFloat = 44

/// 顶上那块（我的信息，没登录时是去登录）：头像多大、和右边的字隔多远
private let avatarSize: CGFloat = 56
private let avatarGap: CGFloat = 12
/// 没登录时头像位置上那个人形图标多大
private let noAvatarIcon: CGFloat = 30

private let todayBone: CGFloat = 36
private let checkInRadius: CGFloat = 10
private let bannerRadius: CGFloat = 16
private let bannerSpinner: CGFloat = 14

/// 外观的三个选项，按这个顺序排
private let appearances: [Appearance] = [.system, .light, .dark]

/// 清空缓存前写清删哪些
private let clearCacheScope = "清空图片和网页的缓存、通知里存的楼层摘录、浏览历史、搜索历史和草稿"

/// "我"页的数据：每次页面出现时悄悄重新取自己的资料和今天的进度，下拉时等取完；出错原因提示在底部标签共用的 toasts 里。
/// 登录着时顺带在后台取一遍首页显示的版块，通用设置页打开就有
@Observable
final class AccountModel {
    /// 正在取今天的进度
    private(set) var todayLoading = false

    /// 正在用记住的密码自动重新登录当前账号
    private(set) var relogging = false

    /// 本机缓存占多少字节，还没算出来时为 nil
    private(set) var cacheBytes: Int?

    @ObservationIgnored private let forum: Forum
    @ObservationIgnored private let toasts: ToastState
    @ObservationIgnored private var info: Task<Void, Never>?
    @ObservationIgnored private var today: Task<Void, Never>?
    @ObservationIgnored private var cacheWork: Task<Void, Never>?

    init(forum: Forum, toasts: ToastState) {
        self.forum = forum
        self.toasts = toasts
    }

    /// 取我的资料和今天的进度，上一次没取完的不要了；登录已失效时只取资料（谁都能看），今天的进度要登录才取得到
    func load(_ uid: Int) {
        info?.cancel()
        today?.cancel()
        info = Task { [weak self, members = forum.members] in
            do {
                try await members.load(uid)
            } catch {
                self?.failed(error)
            }
        }
        guard forum.sessionStore.session.user != nil else { return }
        Task { [homeSections = forum.homeSections] in
            await SiteWork.run(.prefetch("首页版块")) { await homeSections.refresh() }
        }
        todayLoading = true
        today = Task { [weak self, attendance = forum.attendance] in
            do {
                try await attendance.refreshToday()
            } catch {
                self?.failed(error)
            }
            if !Task.isCancelled { self?.todayLoading = false }
        }
    }

    /// 下拉刷新：重新取，两样都取完才返回
    func refresh(_ uid: Int) async {
        load(uid)
        await info?.value
        await today?.value
    }

    /// 算一遍本机缓存占多少，页面出现时调用
    func measureCache() {
        cacheWork?.cancel()
        cacheWork = Task { [weak self, cache = forum.cache] in
            let bytes = await cache.bytes()
            if !Task.isCancelled { self?.cacheBytes = bytes }
        }
    }

    /// 清空缓存，清完再算一遍
    func clearCache() {
        cacheWork?.cancel()
        cacheWork = Task { [weak self, cache = forum.cache] in
            await cache.clear()
            let bytes = await cache.bytes()
            self?.cacheBytes = bytes
        }
    }

    /// 当前账号登录已失效时重新登录：和切换账号一样先用记住的密码自动登录，登录不了时调 onNeedsLogin（参数是要告诉用户的原因）
    func relogin(_ uid: Int, onNeedsLogin: @escaping (String?) -> Void) {
        guard !relogging else { return }
        relogging = true
        Task { [weak self, login = forum.login] in
            let result = await login.switchTo(uid)
            self?.relogging = false
            if case .needsLogin(let note) = result { onNeedsLogin(note) }
        }
    }

    private func failed(_ error: Error) {
        if !(error is CancellationError) { toasts.show(.failed(error.userMessage)) }
    }
}

/// "我"页：我的信息和今天的四项，下面收藏、浏览历史、屏蔽，快捷功能、通用设置、账号与安全，外观、关于，切换账号和退出登录；
/// 登录已失效时照登录着的样子，最上面多一条提示重新登录；没登录时是登录按钮和本机能用的几项。
/// active 是底部栏正停在这一格；页面重新出现（切到这一格、从后面的页面回来）时重新取我的资料和今天的进度。
/// focus 是设置搜索要闪一下的这一页上的那一行，右上角的搜索交给 onSearch，由外壳盖上搜索层。
/// onLogin 打开登录页：uid 是要重新登录的账号，添加账号时为 nil；note 是打开时要告诉用户的话
public struct AccountScreen: View {
    private let forum: Forum
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var settings: Settings
    @ObservedObject private var network: NetworkConfig
    @ObservedObject private var collections: Collections
    @ObservedObject private var attendance: Attendance
    @ObservedObject private var wallet: Wallet
    @ObservedObject private var history: History
    private let toasts: ToastState
    private let active: Bool
    private let focus: SettingFocusRequest?
    private let onOpen: (AccountEntry) -> Void
    private let onLogin: (_ uid: Int?, _ note: String?) -> Void
    private let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    private let onSearch: () -> Void
    @State private var model: AccountModel
    @State private var scrolled = false
    @State private var visible = false
    @State private var switching = false
    @State private var confirmingLogout = false
    @State private var confirmingClear = false

    public init(
        forum: Forum,
        toasts: ToastState,
        active: Bool,
        focus: SettingFocusRequest?,
        onOpen: @escaping (AccountEntry) -> Void,
        onLogin: @escaping (_ uid: Int?, _ note: String?) -> Void,
        onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void,
        onSearch: @escaping () -> Void
    ) {
        self.forum = forum
        sessionStore = forum.sessionStore
        settings = forum.settings
        network = forum.network
        collections = forum.collections
        attendance = forum.attendance
        wallet = forum.wallet
        history = forum.history
        self.toasts = toasts
        self.active = active
        self.focus = focus
        self.onOpen = onOpen
        self.onLogin = onLogin
        self.onOpenProfile = onOpenProfile
        self.onSearch = onSearch
        _model = State(initialValue: AccountModel(forum: forum, toasts: toasts))
    }

    public var body: some View {
        let session = sessionStore.session
        let account = session.account
        let canSwitch = account != nil || !sessionStore.accounts.isEmpty
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground, height: meBarHeight) {
                EmptyView()
            } actions: {
                PlainIconButton("搜索设置", action: onSearch) { Image(icon: .search) }
                if canSwitch {
                    MoreMenu {
                        PopupMenuItem("切换账号") { switching = true }
                        if account != nil {
                            PopupMenuItem("退出登录", destructive: true) { confirmingLogout = true }
                        }
                    }
                }
            }
            RefreshScroll(scrolled: $scrolled, refresh: account.map { account in { await model.refresh(account.uid) } }) { proxy in
                VStack(spacing: 0) {
                    if let account {
                        if case .expired = session {
                            ExpiredBanner(working: model.relogging) {
                                model.relogin(account.uid) { note in onLogin(account.uid, note) }
                            }
                        }
                        loggedIn(account, reachable: session.user != nil)
                    } else {
                        loggedOut
                    }
                }
                .padding(.bottom, groupCardGap)
                .settingFocus(focus, proxy: proxy)
            }
        }
        .background(Theme.groupedBackground)
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .task(id: LoadKey(shown: active && visible, uid: account?.uid, loggedIn: session.user != nil)) {
            guard active, visible else { return }
            model.measureCache()
            if let account { model.load(account.uid) }
        }
        .modal(isPresented: $switching) {
            AccountSwitcher(login: forum.login, sessionStore: forum.sessionStore) { uid, note in
                onLogin(uid, note)
            } onAdd: {
                onLogin(nil, nil)
            }
        }
        .modal(isPresented: $confirmingLogout) {
            ActionPanel(title: "退出登录？", actions: [DialogAction("退出登录", destructive: true) { forum.login.logout() }])
        }
        .modal(isPresented: $confirmingClear) {
            ActionPanel(message: clearCacheScope, actions: [DialogAction(model.cacheBytes.map { "清空 \(sizeText($0))" } ?? "清空", destructive: true, action: model.clearCache)])
        }
    }

    private func loggedIn(_ user: CurrentUser, reachable: Bool) -> some View {
        VStack(spacing: 0) {
            Header(user: user, coin: wallet.balance?.coin) { onOpenProfile(user.uid, user.name) }
            TodayRow(progress: attendance.today, loading: model.todayLoading, reachable: reachable) { onOpen(.checkIn(focus: nil)) }
            GroupCard {
                ValueRow("收藏", value: collections.count.map(String.init), action: { onOpen(.collections) }) { SettingGroup.collections.tile }
                SettingDivider(indented: true)
                historyRow
                SettingDivider(indented: true)
                blocksRow
            }
            settingRows(loggedIn: true)
            GroupCard {
                ActionRow("切换账号", color: Theme.primary) { switching = true }
                SettingDivider()
                ActionRow("退出登录", color: Theme.destructive) { confirmingLogout = true }
            }
            .padding(.top, groupCardGap)
        }
    }

    /// 没登录时：顶上那块点了去登录，下面是本机能用的几项，最下面一张卡是登录，和登录着时退出登录同一个位置；手机上还记着账号时登录上面多一行切换账号
    private var loggedOut: some View {
        VStack(spacing: 0) {
            Button { onLogin(nil, nil) } label: {
                HStack(spacing: avatarGap) {
                    Image(icon: .personFilled)
                        .sized(noAvatarIcon)
                        .foregroundStyle(Theme.outline)
                        .frame(width: avatarSize, height: avatarSize)
                        .background(Theme.surfaceContainerHighest, in: Circle())
                    VStack(alignment: .leading, spacing: 0) {
                        Text("还没有登录").textStyle(.headlineSmall).foregroundStyle(Theme.onSurface)
                        Text("登录后可以签到、收藏和回帖").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(icon: .arrowRight).foregroundStyle(Theme.outline)
                }
                .headerPadding()
                .contentShape(Rectangle())
            }
            .buttonStyle(.highlight)
            GroupCard {
                historyRow
                SettingDivider(indented: true)
                blocksRow
            }
            settingRows(loggedIn: false)
            GroupCard {
                if !sessionStore.accounts.isEmpty {
                    ActionRow("切换账号", color: Theme.primary) { switching = true }
                    SettingDivider()
                }
                ActionRow("登录", color: Theme.primary) { onLogin(nil, nil) }
            }
            .padding(.top, groupCardGap)
        }
    }

    private var historyRow: some View {
        ValueRow("浏览历史", value: String(history.visits.count), action: { onOpen(.history) }) { SettingGroup.history.tile }
    }

    private var blocksRow: some View {
        ValueRow("屏蔽", value: nil, action: { onOpen(.blocks) }) { SettingGroup.blocks.tile }
    }

    /// 功能和账号那张卡：快捷功能（里面有能用的项时才有）、通用设置、消息通知和账号与安全（登录后才有）；app 本身那张卡：外观、网络配置（右边写现在实际怎么连）、清空缓存、关于
    private func settingRows(loggedIn: Bool) -> some View {
        VStack(spacing: groupCardGap) {
            GroupCard {
                if !QuickTool.available(loggedIn: sessionStore.session.user != nil, secondTab: settings.secondTab).isEmpty {
                    ValueRow("快捷功能", value: nil, action: { onOpen(.quickTools) }) { SettingGroup.tools.tile }
                    SettingDivider(indented: true)
                }
                ValueRow("通用设置", value: nil, action: { onOpen(.generalSettings(focus: nil)) }) { SettingGroup.general.tile }
                if loggedIn {
                    SettingDivider(indented: true)
                    ValueRow("消息通知", value: nil, action: { onOpen(.notifications(focus: nil)) }) { SettingGroup.notifications.tile }
                    SettingDivider(indented: true)
                    ValueRow("账号与安全", value: nil, action: { onOpen(.security) }) { SettingGroup.security.tile }
                }
            }
            GroupCard {
                SettingRow("外观") {
                    SettingGroup.appearance.tile
                } trailing: {
                    Segmented(appearances, selected: Binding(get: { settings.appearance }, set: { settings.appearance = $0 }), label: \.label)
                }
                SettingDivider(indented: true)
                ValueRow("网络配置", value: network.inEffect.short, action: { onOpen(.network(focus: nil)) }) { SettingGroup.network.tile }
                SettingDivider(indented: true)
                ValueRow("清空缓存", value: model.cacheBytes.map(sizeText), action: { confirmingClear = true }) { SettingGroup.cache.tile }
                SettingDivider(indented: true)
                ValueRow("关于", value: nil, action: { onOpen(.about(focus: nil)) }) { SettingGroup.about.tile }
            }
        }
        .padding(.top, groupCardGap)
    }
}

/// 占的空间写成"86.4 MB"这样，不到 1 MB 时写几 KB
private func sizeText(_ bytes: Int) -> String {
    let kilobyte = 1024, megabyte = kilobyte * 1024, gigabyte = megabyte * 1024
    if bytes >= gigabyte { return String(format: "%.1f GB", Double(bytes) / Double(gigabyte)) }
    if bytes >= megabyte { return String(format: "%.1f MB", Double(bytes) / Double(megabyte)) }
    return "\((bytes + kilobyte - 1) / kilobyte) KB"
}

/// 什么时候要重新取：页面出现、换了账号、登录失效或重新登录
private struct LoadKey: Equatable {
    let shown: Bool
    let uid: Int?
    let loggedIn: Bool
}

private extension Appearance {
    var label: String {
        switch self {
        case .system: "自动"
        case .light: "浅色"
        case .dark: "深色"
        }
    }
}

private extension View {
    /// 顶上那块四周留的空
    func headerPadding() -> some View {
        padding(.leading, 20).padding(.trailing, 12).padding(.top, 8).padding(.bottom, 10)
    }
}

/// 登录已失效时最上面的一条：红色淡底，左边图标和"登录已失效"，右边"重新登录"，点了重新登录；正在自动登录时右边转圈写"正在登录"
private struct ExpiredBanner: View {
    let working: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(icon: .warning).foregroundStyle(Theme.destructive)
                Text("登录已失效").textStyle(.bodyLarge).foregroundStyle(Theme.onSurface).frame(maxWidth: .infinity, alignment: .leading)
                if working {
                    ArcSpinner(size: bannerSpinner, color: Theme.destructive.color)
                    Text("正在登录").textStyle(.bodyMedium).foregroundStyle(Theme.destructive)
                } else {
                    Text("重新登录").textStyle(.bodyMedium).foregroundStyle(Theme.destructive)
                    Image(icon: .arrowRight).foregroundStyle(Theme.destructive)
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .padding(.vertical, 12)
            .background(Theme.destructiveTile, in: RoundedRectangle(cornerRadius: bannerRadius))
        }
        .buttonStyle(.fade)
        .disabled(working)
        .padding(.horizontal, groupCardMargin)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .pageWidth()
    }
}

/// 我的信息：头像，右边名字和等级标签，下面经验条和还差多少升级，标签和经验条是帖子里同一级的颜色；还不知道有多少鸡腿时没有经验条。点了进自己的主页
private struct Header: View {
    let user: CurrentUser
    let coin: Int?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: avatarGap) {
                Avatar(uid: user.uid, size: avatarSize)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Text(nameOrUid(user.name, user.uid)).textStyle(.headlineSmall).foregroundStyle(Theme.onSurface).lineLimit(1)
                        LevelTag(level: user.level)
                    }
                    if let coin {
                        let progress = NodeSeek.levelProgress(level: user.level, coin: coin)
                        LevelBar(level: user.level, fraction: progress.fraction).padding(.top, 8)
                        Text(progress.toNext.map { "还差 \($0) 鸡腿升 Lv \(progress.next)" } ?? "\(progress.coin) / \(progress.to) 鸡腿")
                            .textStyle(.bodySmall)
                            .foregroundStyle(Theme.onSurfaceVariant)
                            .padding(.top, 5)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(icon: .arrowRight).foregroundStyle(Theme.outline)
            }
            .headerPadding()
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
    }
}

/// 今天的四项，只有字，放在我的信息下面：签到、发帖得鸡腿、评论得鸡腿、免费投喂；拿到的数照常、"/上限"小一号淡一些，签过了是绿色的"+N"。
/// progress 为 nil 时还没取到，reachable 为 false 时登录已失效、取不到；签到那一格点了进签到页
private struct TodayRow: View {
    let progress: TodayProgress?
    let loading: Bool
    let reachable: Bool
    let onOpenCheckIn: () -> Void

    var body: some View {
        Skeleton(active: loading) {
            HStack(spacing: 12) {
                Button(action: onOpenCheckIn) { checkIn }
                    .buttonStyle(.plainFade)
                    .accessibilityHint("打开签到页")
                TodayCell("发帖得鸡腿") { gauge(progress.map { ($0.postCoins, $0.maxPostCoins) }) }
                TodayCell("评论得鸡腿") { gauge(progress.map { ($0.commentCoins, $0.maxCommentCoins) }) }
                TodayCell("免费投喂") { gauge(progress.map { ($0.freeLikes.used, $0.freeLikes.max) }) }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 16)
            .pageWidth()
        }
    }

    /// 签到那一格：签过了是绿色的"+N 已签到"；没签时是签到按钮的样子
    @ViewBuilder
    private var checkIn: some View {
        if let progress {
            if let gain = progress.checkIn {
                TodayCell("已签到") {
                    Text(verbatim: "+\(gain)").textStyle(.titleSmall).fontWeight(.semibold).foregroundStyle(Theme.gained)
                }
            } else {
                TodayCell(NodeSeek.checkInUnsigned) {
                    Text("签到")
                        .textStyle(.labelMedium)
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.onPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 2)
                        .background(Theme.primary, in: RoundedRectangle(cornerRadius: checkInRadius))
                }
            }
        } else {
            TodayCell("签到") { gauge(nil) }
        }
    }

    /// "已经拿了几个/上限"，为 nil 时还没取到画成灰块，登录已失效取不到写"—"
    @ViewBuilder
    private func gauge(_ value: (done: Int, max: Int)?) -> some View {
        if let value {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(verbatim: "\(value.done)").textStyle(.titleSmall).fontWeight(.semibold).foregroundStyle(Theme.onSurface)
                Text(verbatim: "/\(value.max)").textStyle(.labelMedium).foregroundStyle(Theme.outline)
            }
        } else if reachable {
            TextBone(.titleSmall).frame(width: todayBone)
        } else {
            Text(verbatim: "—").textStyle(.titleSmall).fontWeight(.semibold).foregroundStyle(Theme.outline)
        }
    }
}

/// 今天四项的一格：上面是数，下面是名字；四格一样宽
private struct TodayCell<Value: View>: View {
    let label: String
    @ViewBuilder let value: Value

    init(_ label: String, @ViewBuilder value: () -> Value) {
        self.label = label
        self.value = value()
    }

    var body: some View {
        VStack(spacing: 0) {
            value
            Text(label)
                .textStyle(.bodySmall)
                .foregroundStyle(Theme.onSurfaceVariant)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
