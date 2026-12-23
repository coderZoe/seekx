import SeekXCore
import SeekXData
import SeekXEditor
import SeekXUI
import SwiftUI

/// 帖子详情：打开前已经知道的标题和评论数先用上，floor 是打开后要跳到的那一层。
/// onOpenPost 打开别的帖子，onOpenUser 打开一个人（uid 不知道时为 nil，带着被点的那一块），onOpenChat 打开和这个 uid 的私信
public struct PostScreen: View {
    private let forum: Forum
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var settings: Settings
    @ObservedObject private var blocks: Blocks
    private let postId: Int
    private let floor: Int?
    private let onBack: () -> Void
    private let onOpenPost: (_ postId: Int, _ floor: Int?) -> Void
    private let onOpenUser: OpenUser
    private let onOpenChat: (_ uid: Int) -> Void
    private let onOpenLottery: (LotteryDraw) -> Void
    @StateObject private var model: PostModel
    @StateObject private var list = FloorListState()
    @State private var sharing: SharedLink?
    @State private var viewing: ImageAt?
    @Environment(\.openURL) private var openURL

    public init(
        forum: Forum,
        postId: Int,
        title: String?,
        floor: Int?,
        commentCount: Int?,
        onBack: @escaping () -> Void,
        onOpenPost: @escaping (_ postId: Int, _ floor: Int?) -> Void,
        onOpenUser: @escaping OpenUser,
        onOpenChat: @escaping (_ uid: Int) -> Void,
        onOpenLottery: @escaping (LotteryDraw) -> Void
    ) {
        self.forum = forum
        sessionStore = forum.sessionStore
        settings = forum.settings
        blocks = forum.blocks
        self.postId = postId
        self.floor = floor
        self.onBack = onBack
        self.onOpenPost = onOpenPost
        self.onOpenUser = onOpenUser
        self.onOpenChat = onOpenChat
        self.onOpenLottery = onOpenLottery
        _model = StateObject(wrappedValue: PostModel(forum: forum, postId: postId, title: title, commentCount: commentCount))
    }

    public var body: some View {
        let feed = model.feed
        let content = feed.content
        let composer = model.composer
        let visibility = floorVisibility
        EditorScaffold(
            session: composer.target?.session,
            tools: model.editorTools,
            submitting: composer.submitting,
            onSubmit: composer.submit,
            onClose: composer.close,
            toasts: model.toasts,
            floating: list.controlsHeight
        ) { covered in
            page(covered: covered)
        }
        .modal(item: $viewing) { [onlyOn = model.onlyOp.on] at in
            PostGallery(feed: feed, visibility: visibility, onlyOp: onlyOn, at: at)
        }
        .modal(item: pendingReaction) { pending in
            AlertDialog(title: pending.message, actions: [DialogAction("取消"), DialogAction("确定") { model.reactions.confirm(pending) }])
        }
        .modal(item: payment) { [payments = model.payments] payment in
            PaymentPanel(payment: payment, onConfirm: payments.confirm, onClose: payments.close)
        }
        .modal(item: confirmingVote) { [votes = model.votes] id in
            AlertDialog(title: "确认提交投票？", message: "提交后不可修改", actions: [DialogAction("不同意"), DialogAction("同意") { votes.submit(id) }])
        }
        .risingPage(item: postEditing) { [model, sessionStore] editing in
            PostEditPage(editor: model.postEditor, editing: editing, tools: model.editorTools, sessionStore: sessionStore)
        }
        .feeAlert(model.privacy.fee)
        .task { model.open(floor: floor) }
        .onAppear(perform: model.contentLoaded)
        .onChange(of: content.loaded) { _ in model.contentLoaded() }
        .onDisappear { model.flushDrafts() }
    }

    /// 页面本身：顶栏、只看楼主的提示条、楼层列表；covered 是回复面板和键盘盖住页面底部多高
    private func page(covered: CGFloat) -> some View {
        let feed = model.feed
        let content = feed.content
        let onlyOp = model.onlyOp
        let banner = onlyOp.on || onlyOp.switching
        let ownPost = model.ownPost
        let privacy = model.privacy
        return VStack(spacing: 0) {
            TopBar(centered: false, lined: list.scrolled) {
                Text(content.title ?? "")
                    .textStyle(.titleLarge)
                    .lineLimit(1)
                    .opacity(titleInBar ? 1 : 0)
                    .animation(.easeInOut(duration: 0.2), value: titleInBar)
                    .accessibilityHidden(!titleInBar)
            } navigation: {
                BackButton(action: onBack)
            } actions: {
                if !content.comments.isEmpty {
                    if loggedIn {
                        CollectButton(collected: content.collected, busy: model.reactions.collecting) { model.reactions.toggleCollected() }
                    }
                    PostMenu(
                        onEditPost: ownPost ? { [model] in model.editPost() } : nil,
                        onMakePrivate: ownPost && privacy.available ? { privacy.makePrivate() } : nil,
                        onlyOp: onlyOp.on,
                        onToggleOnlyOp: toggleOnlyOp,
                        onOpenInBrowser: openInBrowser
                    ) {
                        sharing = postAddress.map { SharedLink(url: $0, title: content.title) }
                    }
                    .shareSheet($sharing)
                }
            }
            .zIndex(1)
            if banner {
                OnlyOpBanner(loading: onlyOp.switching, onExit: exitOnlyOp)
                    .transition(.move(edge: .top))
            }
            Group {
                if content.comments.isEmpty {
                    PageStatus(feed: feed, title: content.title, opensAtStart: opensAtStart, withActions: loggedIn, onBack: onBack)
                } else {
                    FloorList(
                        feed: feed,
                        onlyOp: onlyOp,
                        riskAlert: model.riskAlert,
                        rows: rows,
                        context: contentContext,
                        actions: floorActions,
                        levels: settings.showLevels ? forum.levels : nil,
                        state: list,
                        onCompose: loggedIn && model.writable ? { [composer = model.composer] in composer.compose() } : nil,
                        bottomSpace: covered,
                        onFloorsSeen: model.floorsSeen
                    )
                }
            }
            .frame(maxHeight: .infinity)
        }
        .animation(bannerMotion, value: banner)
        .background(Theme.surface)
    }

    /// 打开着的编辑主楼；编辑页收起时没发出去的存成草稿
    private var postEditing: Binding<PostEditing?> {
        let editor = model.postEditor
        return Binding { editor.editing } set: { if $0 == nil { editor.close() } }
    }

    /// 帖子的网页地址，分享和在浏览器打开用
    private var postAddress: URL? {
        URL(string: NodeSeek.postShareUrl(postId))
    }

    private func toggleOnlyOp() {
        if model.onlyOp.on { exitOnlyOp() } else { model.onlyOp.open() }
    }

    /// 退出只看楼主，停在现在看的那一层
    private func exitOnlyOp() {
        model.onlyOp.close(at: list.viewedFloor)
    }

    private func openInBrowser() {
        openURL.outside(NodeSeek.postShareUrl(postId), toasts: model.toasts)
    }

    /// 登录着：表态、收藏这些要登录的操作才显示
    private var loggedIn: Bool {
        if case .loggedIn = sessionStore.session { true } else { false }
    }

    private var floorActions: FloorActions? {
        guard loggedIn else { return nil }
        let model = model
        return FloorActions(
            react: { model.reactions.react($0, $1) },
            sending: model.reactions.sending,
            writable: model.writable,
            isMine: { model.isMine($0) },
            quote: { model.quote($0) },
            reply: { model.reply($0) },
            edit: { model.edit($0) }
        )
    }

    /// 打开着的付款面板；面板收起时这次付款结束
    private var payment: Binding<Payment?> {
        let payments = model.payments
        return Binding { payments.current } set: { if $0 == nil { payments.close() } }
    }

    /// 在问要不要提交投票；对话框收起时不再问
    private var confirmingVote: Binding<Int?> {
        let votes = model.votes
        return Binding { votes.confirming } set: { if $0 == nil { votes.cancel() } }
    }

    /// 在问要不要投喂鸡腿或反对；对话框收起时（点了取消、点了外面）不再问
    private var pendingReaction: Binding<PendingReaction?> {
        let reactions = model.reactions
        return Binding { reactions.pending } set: { if $0 == nil { reactions.cancel() } }
    }

    /// 从第 1 页打开：没有要跳的楼层，或者要跳的楼层就在第 1 页
    private var opensAtStart: Bool {
        floor.map { NodeSeek.pageOfFloor($0) == NodeSeek.firstPage } ?? true
    }

    /// 正文里看不到标题时，顶栏显示标题。还没有内容时，只有占位里画了标题才看得到
    private var titleInBar: Bool {
        let feed = model.feed
        if feed.content.comments.isEmpty { return !(feed.loading && opensAtStart) }
        return feed.content.firstPage > 1 || list.titleHidden
    }

    /// 屏蔽的人的楼层怎么显示
    private var floorVisibility: FloorVisibility {
        FloorVisibility(blocks: blocks.list, folding: settings.blockedReplies == .folded, unfolded: model.feed.content.unfolded)
    }

    private var rows: [PostRow] {
        let onlyOp = model.onlyOp
        return buildRows(
            model.feed.content,
            visibility: floorVisibility,
            riskAlert: model.riskAlert.text,
            onlyOp: onlyOp.on,
            switching: onlyOp.switching,
            signatures: settings.showSignatures
        )
    }

    private var contentContext: ContentContext {
        let model = model
        let uids = model.feed.uids
        let canAct = loggedIn
        var context = ContentContext(
            openFloor: { model.jumpTo($0) },
            openPost: { [postId, onOpenPost] id, floor in
                if id == postId { model.jumpTo(floor ?? 0) } else { onOpenPost(id, floor) }
            },
            openUser: { [onOpenUser] uid, name, anchor in onOpenUser(uid ?? name.flatMap { uids[$0] }, name, anchor) },
            openOutside: { [openURL, toasts = model.toasts] in openURL.outside($0, toasts: toasts) },
            openImage: { [$viewing] url, floor in $viewing.wrappedValue = ImageAt(floor: floor, url: url) },
            toasts: model.toasts,
            uids: uids,
            imageSizes: model.imageSizes,
            blockStates: model.blockStates
        )
        context.vote = { [votes = model.votes] id in AnyView(VoteCard(id: id, votes: votes, canVote: canAct)) }
        context.receive = { [payments = model.payments] code in AnyView(PostReceiveCard(code: code, payments: payments, loggedIn: canAct)) }
        context.openChat = onOpenChat
        context.openLottery = onOpenLottery
        return context
    }
}

/// 只看楼主的提示条展开、收起：0.2 秒，先快后慢
private let bannerMotion = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.2)

/// 顶栏右边的更多：自己的帖子最上面是编辑帖子、设为私有（为 nil 时不显示），接着是只看楼主（打开时打勾）、在浏览器打开、分享
private struct PostMenu: View {
    let onEditPost: (() -> Void)?
    let onMakePrivate: (() -> Void)?
    let onlyOp: Bool
    let onToggleOnlyOp: () -> Void
    let onOpenInBrowser: () -> Void
    let onShare: () -> Void
    @State private var open = false

    var body: some View {
        PlainIconButton("更多", action: { open = true }) { Image(icon: .moreHoriz) }
            .popupMenu(isPresented: $open) {
                if let onEditPost {
                    PopupMenuItem("编辑帖子", icon: Image(icon: .edit), action: onEditPost)
                }
                if let onMakePrivate {
                    PopupMenuItem("设为私有", icon: Image(icon: .lock), action: onMakePrivate)
                }
                PopupMenuItem("只看楼主", icon: Image(icon: .person), checked: onlyOp, action: onToggleOnlyOp)
                PopupMenuItem("在浏览器打开", icon: Image(icon: .openInNew), action: onOpenInBrowser)
                PopupMenuItem("分享", icon: Image(icon: .share), action: onShare)
            }
    }
}

/// 顶栏的收藏：收藏了是红色的星；发出去、站点还没回话（busy）时星换成同色的小转圈，点了不起作用
private struct CollectButton: View {
    let collected: Bool
    let busy: Bool
    let action: () -> Void

    var body: some View {
        PlainIconButton("收藏", action: action) {
            Group {
                if busy { ArcSpinner(size: 22) } else { Image(icon: .star).sized(22) }
            }
            .foregroundStyle(collected ? Theme.reacted : Theme.onSurface)
        }
        .accessibilityAddTraits(collected ? .isSelected : [])
    }
}
