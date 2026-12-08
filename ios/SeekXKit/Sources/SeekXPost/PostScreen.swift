import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 帖子详情：打开前已经知道的标题和评论数先用上，floor 是打开后要跳到的那一层。
/// onOpenPost 打开别的帖子，onOpenUser 打开一个人（uid 不知道时为 nil）
public struct PostScreen: View {
    private let forum: Forum
    private let postId: Int
    private let floor: Int?
    private let onBack: () -> Void
    private let onOpenPost: (_ postId: Int, _ floor: Int?) -> Void
    private let onOpenUser: (_ uid: Int?, _ name: String?) -> Void
    @State private var model: PostModel
    @State private var list = FloorListState()
    @Environment(\.openURL) private var openURL

    public init(
        forum: Forum,
        postId: Int,
        title: String?,
        floor: Int?,
        commentCount: Int?,
        onBack: @escaping () -> Void,
        onOpenPost: @escaping (_ postId: Int, _ floor: Int?) -> Void,
        onOpenUser: @escaping (_ uid: Int?, _ name: String?) -> Void
    ) {
        self.forum = forum
        self.postId = postId
        self.floor = floor
        self.onBack = onBack
        self.onOpenPost = onOpenPost
        self.onOpenUser = onOpenUser
        _model = State(initialValue: PostModel(forum: forum, postId: postId, title: title, commentCount: commentCount))
    }

    public var body: some View {
        let feed = model.feed
        let content = feed.content
        VStack(spacing: 0) {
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
                if !content.comments.isEmpty, loggedIn {
                    CollectButton(collected: content.collected) { model.reactions.toggleCollected() }
                }
            }
            Group {
                if content.comments.isEmpty {
                    PageStatus(feed: feed, title: content.title, opensAtStart: opensAtStart, onBack: onBack)
                } else {
                    FloorList(feed: feed, rows: rows, context: contentContext, actions: floorActions, state: list)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .background(Theme.surface)
        .overlay { ToastHost(model.toasts) }
        .modal(item: pendingReaction) { pending in
            AlertDialog(title: pending.message, actions: [DialogAction("取消"), DialogAction("确定") { model.reactions.confirm(pending) }])
        }
        .task { model.open(floor: floor) }
        .onChange(of: content.loaded, initial: true) { model.recordVisit() }
    }

    /// 登录着：表态、收藏这些要登录的操作才显示
    private var loggedIn: Bool {
        if case .loggedIn = forum.login.session { true } else { false }
    }

    private var floorActions: FloorActions? {
        guard loggedIn else { return nil }
        let reactions = model.reactions
        return FloorActions(react: { reactions.react($0, $1) })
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

    private var rows: [PostRow] {
        let settings = forum.settings
        let visibility = FloorVisibility(blocks: forum.blocks.list, folding: settings.blockedReplies == .folded, unfolded: model.feed.content.unfolded)
        return buildRows(model.feed.content, visibility: visibility, signatures: settings.showSignatures)
    }

    private var contentContext: ContentContext {
        let feed = model.feed
        let uids = feed.uids
        return ContentContext(
            openFloor: { feed.jumpTo($0) },
            openPost: { [postId, onOpenPost] id, floor in
                if id == postId { feed.jumpTo(floor ?? 0) } else { onOpenPost(id, floor) }
            },
            openUser: { [onOpenUser] uid, name in onOpenUser(uid ?? name.flatMap { uids[$0] }, name) },
            openOutside: { [openURL, toasts = model.toasts] address in
                guard let url = URL(string: address) else {
                    toasts.show(.failed(noAppForLink))
                    return
                }
                openURL(url) { accepted in
                    if !accepted { toasts.show(.failed(noAppForLink)) }
                }
            },
            openImage: { _ in },
            toasts: model.toasts,
            uids: uids,
            imageSizes: model.imageSizes,
            blockStates: model.blockStates
        )
    }
}

/// 系统里没有能打开这个链接的 app 时的提示
private let noAppForLink = "没有应用能打开这个链接"

/// 顶栏的收藏：收藏了是红色的星
private struct CollectButton: View {
    let collected: Bool
    let action: () -> Void

    var body: some View {
        PlainIconButton("收藏", action: action) {
            Image(icon: .star).sized(22).foregroundStyle(collected ? Theme.reacted : Theme.onSurface)
        }
        .accessibilityAddTraits(collected ? .isSelected : [])
    }
}
