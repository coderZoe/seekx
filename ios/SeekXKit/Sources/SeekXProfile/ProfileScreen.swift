import Combine
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI
import UIKit

/// 收起后顶栏中间的小头像
private let barAvatar: CGFloat = 26

/// 顶栏的小头像和名字在头部收起过半后才出现
private let titleFrom: CGFloat = 0.5

private let tabHeight: CGFloat = 48
private let tabPadding: CGFloat = 16
private let tabEdge: CGFloat = 8
private let indicatorHeight: CGFloat = 3

/// 换标签时字色渐变、下面那道线滑过去
private let tabMotion = Animation.spring(response: 0.25, dampingFraction: 1)

/// 头像主色换上来时头部的颜色渐变过去
private let toneFade = Animation.easeInOut(duration: 0.3)

/// 主页下面的三个标签
private enum ProfileTab: CaseIterable {
    case readme, posts, comments
}

/// 用户主页的数据：用户信息，主题帖和评论两个列表，屏蔽和解除屏蔽；页面第一次出现时取用户信息、在后台向站点核对一次他的头像
final class ProfileModel: ObservableObject {
    let toasts: ToastState
    let member: MemberState
    let blocking: BlockButtons

    /// 正在给这个人转账，面板开着时不为 nil
    @Published private(set) var transfer: TransferModel?
    let posts: PagedList<MemberPost, Int>
    let comments: PagedList<MemberComment, Int>
    let imageSizes = ImageSizes()
    let blockStates = BlockStates()

    private let members: Members
    private let blocks: Blocks
    private let wallet: Wallet
    private let uid: Int
    private var opened = false
    private var readme: (markdown: String?, blocks: [Block]) = (nil, [])

    /// 页面读这个人的资料和屏蔽按钮，这两部分变了跟着通知
    private var parts: AnyCancellable?

    init(members: Members, blocks: Blocks, wallet: Wallet, uid: Int, name: String?) {
        let toasts = ToastState()
        self.toasts = toasts
        self.members = members
        self.blocks = blocks
        self.wallet = wallet
        self.uid = uid
        member = MemberState(members: members, uid: uid, name: name) { toasts.show(.failed($0)) }
        blocking = BlockButtons(blocks: blocks) { toasts.show(.failed($0)) }
        posts = PagedList(id: \.postId, errorText: { $0.userMessage }) { page in
            let result = try await members.posts(uid, page: page)
            return (result.items, result.next)
        }
        comments = PagedList(id: { CommentKey(postId: $0.postId, floor: $0.floor) }, errorText: { $0.userMessage }) { page in
            let result = try await members.comments(uid, page: page)
            return (result.items, result.next)
        }
        parts = member.objectWillChange.merge(with: blocking.objectWillChange).sink { [weak self] in self?.objectWillChange.send() }
    }

    func open() {
        guard !opened else { return }
        opened = true
        member.load()
        blocks.retryIfFailed()
        Task { [members, uid] in await members.refreshAvatar(uid) }
    }

    /// 我改了资料或头像：重新取用户信息
    func profileChanged() {
        member.load()
    }

    /// 打开转账面板：转出后提示一声，重新取用户信息（他的星辰数变了）
    func openTransfer() {
        guard transfer == nil else { return }
        let next = TransferModel(wallet: wallet, uid: uid) { [weak self] amount in
            self?.toasts.show(.done("已转账 \(amount) 星辰"))
            self?.member.load()
        }
        next.open()
        transfer = next
    }

    /// 转账面板收起了
    func closeTransfer() {
        transfer = nil
    }

    /// 下拉刷新：重新取用户信息，打开过的列表重新取第 1 页，都做完再返回
    func refresh() async {
        let info = member.load()
        async let postsDone: Void = posts.refresh(toasts: toasts)
        async let commentsDone: Void = comments.refresh(toasts: toasts)
        _ = await (info.value, postsDone, commentsDone)
    }

    /// 个人说明按站点的 Markdown 规则分好的块，说明没变时不重新分
    func readmeBlocks(_ markdown: String?) -> [Block] {
        if markdown != readme.markdown {
            readme = (markdown, markdown.map(NodeSeek.readmeBlocks) ?? [])
        }
        return readme.blocks
    }
}

/// 评论在列表里用帖子和楼层认出来
private struct CommentKey: Hashable {
    let postId: Int
    let floor: Int
}

/// 主页滚到了哪：头部在滚动区里的上沿和它的高度。只有跟着滚动变的几块（顶栏、标签栏、头部的裁切）看着它，滚动时整页不用重画
final class ProfileScroll: ObservableObject {
    @Published var headerTop: CGFloat = 0
    @Published var headerHeight: CGFloat = 0

    /// 头部最多能往上推多少：推完时标签栏的上沿贴着顶栏下沿（barBottom）
    func range(_ barBottom: CGFloat) -> CGFloat {
        max(headerHeight - sheetOverlap - barBottom, 0)
    }

    /// 头部收起了几成，0 是完全展开，1 是完全收起
    func fraction(_ barBottom: CGFloat) -> CGFloat {
        let range = range(barBottom)
        return range > 0 ? min(max(-headerTop / range, 0), 1) : 0
    }

    /// 标签栏贴在顶栏下面了
    func pinned(_ barBottom: CGFloat) -> Bool {
        -headerTop >= range(barBottom)
    }

    /// 标签栏要往下挪多少才能停在顶栏下面，还没滚到时是 0
    func pinOffset(_ barBottom: CGFloat) -> CGFloat {
        max(-headerTop - range(barBottom), 0)
    }
}

/// 用户主页：顶部是头像取色的渐变底，放头像、名字、简介、数字和关注、私信按钮，下面是说明、主题帖、评论三个标签，点标签切换；
/// 往上滑时头部收进顶栏，标签栏停在顶栏下面。onOpenPost 的 title 是打开前已经知道的标题，floor 是要跳到的楼层
public struct ProfileScreen: View {
    private let forum: Forum
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var myProfile: MyProfile
    @ObservedObject private var blocks: Blocks
    @ObservedObject private var history: History
    private let uid: Int
    private let name: String?
    private let onBack: () -> Void
    private let onOpenPost: (_ postId: Int, _ title: String?, _ floor: Int?) -> Void
    private let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    private let onMessage: (_ uid: Int, _ name: String?) -> Void
    private let own: OwnPages
    private let onEditProfile: () -> Void
    private let onOpenLottery: (LotteryDraw) -> Void
    @StateObject private var model: ProfileModel
    @State private var scroll = ProfileScroll()
    @State private var tab = ProfileTab.readme
    @State private var tone: UIColor?
    @State private var sharing: SharedLink?
    @State private var viewing: String?
    @State private var confirmingBlock = false
    @Environment(\.siteImage) private var loadImage
    @Environment(\.siteImageVersions) private var imageVersions
    @Environment(\.openURL) private var openURL

    public init(
        forum: Forum,
        uid: Int,
        name: String?,
        onBack: @escaping () -> Void,
        onOpenPost: @escaping (_ postId: Int, _ title: String?, _ floor: Int?) -> Void,
        onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void,
        onMessage: @escaping (_ uid: Int, _ name: String?) -> Void,
        onOpenFollows: @escaping (FollowTab) -> Void,
        onOpenCoins: @escaping () -> Void,
        onOpenStardust: @escaping () -> Void,
        onEditProfile: @escaping () -> Void,
        onOpenLottery: @escaping (LotteryDraw) -> Void
    ) {
        self.forum = forum
        sessionStore = forum.sessionStore
        myProfile = forum.myProfile
        blocks = forum.blocks
        history = forum.history
        self.uid = uid
        self.name = name
        self.onBack = onBack
        self.onOpenPost = onOpenPost
        self.onOpenProfile = onOpenProfile
        self.onMessage = onMessage
        own = OwnPages(onOpenFollows: onOpenFollows, onOpenCoins: onOpenCoins, onOpenStardust: onOpenStardust)
        self.onEditProfile = onEditProfile
        self.onOpenLottery = onOpenLottery
        _model = StateObject(wrappedValue: ProfileModel(members: forum.members, blocks: forum.blocks, wallet: forum.wallet, uid: uid, name: name))
    }

    public var body: some View {
        let state = model.member
        let member = state.member
        let shownName = member?.name ?? name
        let colors = Theme.tonedHeader(tone)
        let session = sessionStore.session
        let isMe = session.isMe(uid)
        let actionsShown = session.user != nil && !isMe
        let blocking = model.blocking
        GeometryReader { proxy in
            let barBottom = proxy.safeAreaInsets.top + topBarHeight
            ZStack(alignment: .top) {
                RefreshScroll(indicatorTop: barBottom, indicatorColor: Theme.contentOnDark, refresh: model.refresh) { reader in
                    VStack(spacing: 0) {
                        ProfileHeader(
                            uid: uid,
                            name: name,
                            lookup: state.lookup,
                            following: state.following,
                            actionsShown: actionsShown,
                            blocked: blocking.stateOf(uid) == .yes,
                            topSpace: barBottom,
                            own: isMe ? own : nil,
                            onFollow: state.toggleFollow,
                            onMessage: { onMessage(uid, shownName) },
                            onRetry: { state.load() },
                            onCopy: { Clipboard.copy($0, toasts: model.toasts) }
                        )
                        .modifier(HiddenUnderBar(scroll: scroll, barBottom: barBottom))
                        .background(LinearGradient(colors: colors.map(\.color), startPoint: .top, endPoint: .bottom))
                        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .refreshScroll) }) { frame in
                            scroll.headerTop = frame.minY
                            scroll.headerHeight = frame.height
                        }
                        .overlay(alignment: .top) { SheetAnchor(scroll: scroll, barBottom: barBottom) }
                        SheetTabs(selected: tab, posts: member?.posts, comments: member?.comments, behind: colors[1], scroll: scroll, barBottom: barBottom) { next in
                            guard next != tab else { return }
                            let pinned = scroll.pinned(barBottom)
                            tab = next
                            if pinned { reader.scrollTo(sheetAnchor, anchor: .top) }
                        }
                        .padding(.top, -sheetOverlap)
                        .zIndex(1)
                        tabContent(state)
                            // 内容再少也铺满标签栏下面，头部总能收进顶栏
                            .frame(maxWidth: .infinity, minHeight: max(proxy.size.height - topBarHeight - tabHeight, 0), alignment: .top)
                            .background(Theme.surface)
                    }
                }
                .ignoresSafeArea(edges: .top)
                ProfileBar(uid: uid, name: shownName ?? "uid \(uid)", color: colors[1], scroll: scroll, barBottom: barBottom, onBack: onBack) {
                    if isMe {
                        PlainIconButton("编辑资料", action: onEditProfile) { Image(icon: .barEdit) }
                        PlainIconButton("分享", action: share) { Image(icon: .barShare) }
                    } else {
                        MoreMenu {
                            if actionsShown {
                                PopupMenuItem("转账", icon: Image(icon: .stardust), action: model.openTransfer)
                            }
                            PopupMenuItem("分享", icon: Image(icon: .share), action: share)
                            if actionsShown {
                                let blocked = blocking.stateOf(uid) == .yes
                                PopupMenuItem(blocked ? "解除屏蔽" : "屏蔽", icon: Image(icon: .block), destructive: !blocked) { confirmingBlock = true }
                                    .disabled(!blocking.canChange(uid, name: shownName) || blocking.changing(uid))
                            }
                        }
                    }
                }
                .shareSheet($sharing)
            }
        }
        // 下拉时头部往下挪，露出来的那块是头部最上面的颜色；滚到底再往上推时露出的是页面底色
        .background {
            VStack(spacing: 0) {
                Rectangle().fill(colors[0])
                Rectangle().fill(Theme.surface)
            }
            .ignoresSafeArea()
        }
        // 顶部是深色底，停在这一页时状态栏用白字
        .toolbarColorScheme(.dark, for: .navigationBar)
        .overlay { ToastHost(model.toasts) }
        .modal(item: $viewing) { url in ImageViewer(url: url) }
        .modal(isPresented: $confirmingBlock) { BlockConfirm(buttons: blocking, blocks: blocks, uid: uid, name: shownName) }
        .modal(item: Binding(get: { model.transfer }, set: { if $0 == nil { model.closeTransfer() } })) { transfer in
            TransferPanel(model: transfer, wallet: forum.wallet, name: shownName ?? "uid \(uid)")
        }
        .task { model.open() }
        .onChange(of: myProfile.revision) { _ in
            if sessionStore.session.isMe(uid) { model.profileChanged() }
        }
        .task(id: imageVersions[NodeSeek.avatarUrl(uid)] ?? 0) {
            guard let avatar = await loadImage(NodeSeek.avatarUrl(uid), nil) else { return }
            let found = await avatarTone(avatar.still)
            withAnimation(toneFade) { tone = found }
        }
    }

    @ViewBuilder
    private func tabContent(_ state: MemberState) -> some View {
        switch tab {
        case .readme:
            ReadmeView(lookup: state.lookup, blocks: model.readmeBlocks(state.member?.readme), context: readmeContext)
        case .posts:
            MemberPostList(list: model.posts, emptyText: "还没有主题帖", marked: history.marked, inSheet: true) { onOpenPost($0.postId, $0.title, nil) }
        case .comments:
            CommentList(list: model.comments) { onOpenPost($0.postId, $0.title, $0.floor) }
        }
    }

    /// 交给系统分享这个人主页的网址
    private func share() {
        guard let url = URL(string: NodeSeek.memberShareUrl(uid)) else { return }
        sharing = SharedLink(url: url, title: model.member.member?.name ?? name)
    }

    /// 个人说明里的链接：站内的帖子、主页、私信在 app 里打开，图片在 app 里看，别的交给系统
    private var readmeContext: ContentContext {
        let model = model
        var context = ContentContext(
            openFloor: { _ in },
            openPost: { [onOpenPost] id, floor in onOpenPost(id, nil, floor) },
            openUser: nil,
            openOutside: { [openURL, toasts = model.toasts] in openURL.outside($0, toasts: toasts) },
            openImage: { [$viewing] url, _ in $viewing.wrappedValue = url },
            toasts: model.toasts,
            uids: [:],
            imageSizes: model.imageSizes,
            blockStates: model.blockStates
        )
        context.openProfile = { [onOpenProfile] in onOpenProfile($0, nil) }
        context.openChat = { [onMessage] in onMessage($0, nil) }
        context.openLottery = onOpenLottery
        return context
    }
}

/// 切换标签时滚回这里：头部推到底、标签栏贴着顶栏的位置
private let sheetAnchor = "sheet"

/// 头部里离上沿一个收起距离的一个点，标签有它的 id：滚到它在最上面时，标签栏正好贴着顶栏
private struct SheetAnchor: View {
    @ObservedObject var scroll: ProfileScroll
    let barBottom: CGFloat

    var body: some View {
        Color.clear
            .frame(height: 0)
            .id(sheetAnchor)
            .padding(.top, scroll.range(barBottom))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 头部的内容滚到顶栏后面的部分不画：顶栏的底色是渐渐变实的，没变实时不让字和头像从后面透出来
private struct HiddenUnderBar: ViewModifier {
    @ObservedObject var scroll: ProfileScroll
    let barBottom: CGFloat

    func body(content: Content) -> some View {
        content.mask(alignment: .top) {
            Rectangle().padding(.top, max(barBottom - scroll.headerTop, 0))
        }
    }
}

/// 顶栏：返回、收起后出现的小头像和名字、右边的 actions（自己的主页是编辑资料和分享，别人的是"更多"菜单），头部收起时底色渐渐变实
private struct ProfileBar<Actions: View>: View {
    let uid: Int
    let name: String
    let color: ThemeColor
    @ObservedObject var scroll: ProfileScroll
    let barBottom: CGFloat
    let onBack: () -> Void
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        let fraction = scroll.fraction(barBottom)
        let titleShown = min(max((fraction - titleFrom) / (1 - titleFrom), 0), 1)
        TopBar(color: color.opacity(fraction)) {
            HStack(spacing: 8) {
                Avatar(uid: uid, size: barAvatar)
                Text(name).textStyle(.titleMedium).foregroundStyle(Theme.contentOnDark)
            }
            .opacity(titleShown)
            .accessibilityHidden(titleShown == 0)
        } navigation: {
            BackButton(action: onBack).foregroundStyle(Theme.contentOnDark)
        } actions: {
            actions().foregroundStyle(Theme.contentOnDark)
        }
    }
}

/// 圆角的标签栏：说明、主题帖、评论，选中的字深一些、下面一道主色的线，字大到放不下时左右滑；往上滑到顶栏下面就停住，下面的列表从它后面滑过。
/// 圆角后面垫着 behind（头部最下面的颜色），停住时圆角外面和顶栏连成一片
private struct SheetTabs: View {
    let selected: ProfileTab
    let posts: Int?
    let comments: Int?
    let behind: ThemeColor
    @ObservedObject var scroll: ProfileScroll
    let barBottom: CGFloat
    let onSelect: (ProfileTab) -> Void
    @Namespace private var indicator

    var body: some View {
        HorizontalScroll {
            tabs.padding(.horizontal, tabEdge)
        }
        .background {
            ZStack {
                Rectangle().fill(behind)
                UnevenRoundedRectangle(topLeadingRadius: sheetOverlap, topTrailingRadius: sheetOverlap).fill(Theme.surface)
            }
        }
        .offset(y: scroll.pinOffset(barBottom))
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(ProfileTab.allCases, id: \.self) { tab in
                let chosen = tab == selected
                Button { onSelect(tab) } label: {
                    Text(label(tab))
                        .textStyle(.titleSmall)
                        .fontWeight(chosen ? .semibold : .regular)
                        .foregroundStyle(chosen ? Theme.onSurface : Theme.unselected)
                        .lineLimit(1)
                        .padding(.horizontal, tabPadding)
                        .frame(minHeight: tabHeight)
                        .overlay(alignment: .bottom) {
                            if chosen {
                                UnevenRoundedRectangle(topLeadingRadius: indicatorHeight, topTrailingRadius: indicatorHeight)
                                    .fill(Theme.primary)
                                    .frame(height: indicatorHeight)
                                    .padding(.horizontal, tabPadding)
                                    .matchedGeometryEffect(id: "indicator", in: indicator)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.fade)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .animation(tabMotion, value: selected)
    }

    private func label(_ tab: ProfileTab) -> String {
        switch tab {
        case .readme: "说明"
        case .posts: ["主题帖", posts.map(String.init)].compactMap { $0 }.joined(separator: " ")
        case .comments: ["评论", comments.map(String.init)].compactMap { $0 }.joined(separator: " ")
        }
    }
}
