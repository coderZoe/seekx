import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 一个通知列表：列表里第一次见到的没看过的通知记成新的、标为已读，有新通知时先只显示新的；评论可以直接点赞
@Observable
final class NoticeModel {
    let toasts: ToastState
    let imageSizes = ImageSizes()
    let blockStates = BlockStates()

    /// 点过赞的评论
    private(set) var upvoted: Set<Int> = []

    /// 这一页开着时见到的还没看过的通知
    private var fresh: Set<Int> = []

    /// 用户点了"查看历史消息"或者下拉过
    private var showingAll = false

    @ObservationIgnored let tab: NoticeTab
    @ObservationIgnored private let notices: Notices
    @ObservationIgnored private let reactions: Reactions
    @ObservationIgnored private let actions: Work

    /// 这一页现在给哪个账号看，换了账号时新旧通知、点过的赞都从头算
    @ObservationIgnored private var owner: Int?

    init(forum: Forum, tab: NoticeTab) {
        self.tab = tab
        notices = forum.notices
        reactions = forum.reactions
        let toasts = ToastState()
        self.toasts = toasts
        actions = Work { toasts.show(.failed($0.userMessage)) }
    }

    /// 列表的全部通知，还没取到时为 nil
    var all: [Notice]? { notices.lists.notices(tab) }

    /// 现在显示的通知：有新通知、还没要看全部时只有新的，还没取到时为 nil
    var shown: [Notice]? {
        all.map { all in onlyNew ? all.filter { fresh.contains($0.key) } : all }
    }

    /// 只显示了新的，下面还有历史通知可以看
    var hasHistory: Bool { onlyNew && (all ?? []).contains { !fresh.contains($0.key) } }

    private var onlyNew: Bool { !showingAll && !fresh.isEmpty }

    /// 页面显示时、换了账号时调：这个账号的通知还没取过时取一次
    func open(for uid: Int?) {
        if uid != owner {
            owner = uid
            fresh = []
            showingAll = false
            upvoted = []
        }
        if all == nil { actions.launch { [notices] in try await notices.refresh() } }
    }

    /// 列表里第一次见到的没看过的通知：记成新的，再标为已读
    func see() {
        let unread = (all ?? []).filter { !$0.viewed && !fresh.contains($0.key) }
        guard !unread.isEmpty else { return }
        fresh.formUnion(unread.map(\.key))
        notices.markViewed(unread)
    }

    /// 列表滑到了显示着的第 index 条：换成它在全部通知里的位置交给 `Notices`，去取附近缺的楼层内容
    func reached(_ index: Int) {
        guard let shown, let all, shown.indices.contains(index) else { return }
        let key = shown[index].key
        notices.viewing(tab, lastVisible: all.firstIndex { $0.key == key } ?? 0)
    }

    /// 下拉刷新：显示全部，重新取，取完才返回
    func pull() async {
        showingAll = true
        do {
            try await notices.refresh()
        } catch is CancellationError {
            return
        } catch {
            toasts.show(.failed(error.userMessage))
        }
    }

    func showAll() {
        showingAll = true
    }

    /// 给这条评论点赞，没点成时恢复
    func upvote(_ comment: CommentNotice) {
        let id = comment.commentId
        guard !upvoted.contains(id) else { return }
        upvoted.insert(id)
        actions.launch { [weak self, reactions] in
            do {
                _ = try await reactions.react(commentId: id, reaction: .upvote)
            } catch {
                self?.upvoted.remove(id)
                throw error
            }
        }
    }
}

/// 一个通知列表：点一条打开帖子并跳到那一层，只显示新通知时下面是"查看历史消息"
public struct NoticeScreen: View {
    private let forum: Forum
    private let onBack: () -> Void
    private let onOpenPost: (_ postId: Int, _ title: String?, _ floor: Int?) -> Void
    private let onOpenUser: (_ uid: Int?, _ name: String?) -> Void
    private let onOpenChat: (_ uid: Int) -> Void
    @State private var model: NoticeModel
    @State private var scrolled = false
    @State private var viewing: ViewedImage?
    @Environment(\.openURL) private var openURL

    public init(
        forum: Forum,
        tab: NoticeTab,
        onBack: @escaping () -> Void,
        onOpenPost: @escaping (_ postId: Int, _ title: String?, _ floor: Int?) -> Void,
        onOpenUser: @escaping (_ uid: Int?, _ name: String?) -> Void,
        onOpenChat: @escaping (_ uid: Int) -> Void
    ) {
        self.forum = forum
        self.onBack = onBack
        self.onOpenPost = onOpenPost
        self.onOpenUser = onOpenUser
        self.onOpenChat = onOpenChat
        _model = State(initialValue: NoticeModel(forum: forum, tab: tab))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled) {
                Text(model.tab.title).textStyle(.titleLarge).lineLimit(1)
            } navigation: {
                BackButton(action: onBack)
            }
            content
        }
        .background(Theme.surface)
        .overlay { ToastHost(model.toasts) }
        .modal(item: $viewing) { ImageViewer(url: $0.url) }
        .task(id: forum.login.session.user?.uid) { model.open(for: forum.login.session.user?.uid) }
        .onChange(of: model.all, initial: true) { model.see() }
    }

    @ViewBuilder
    private var content: some View {
        let contents = forum.notices.contents
        let context = contentContext
        RefreshScroll(scrolled: $scrolled, refresh: model.pull) { _ in
            if let shown = model.shown {
                if shown.isEmpty {
                    StatusView(icon: Image(icon: .notifications), title: "还没有通知").containerRelativeFrame(.vertical)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.element.key) { index, notice in
                            NoticeRowView(
                                notice: notice,
                                contents: contents,
                                upvoted: model.upvoted,
                                context: context,
                                onOpenPost: onOpenPost,
                                onUpvote: model.upvote
                            )
                            .onAppear { model.reached(index) }
                        }
                        if model.hasHistory {
                            Button(action: model.showAll) {
                                Text("查看历史消息")
                                    .textStyle(.bodyMedium)
                                    .foregroundStyle(Theme.onSurfaceVariant)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 18)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.highlight)
                        }
                    }
                }
            } else {
                NoticeListBone()
            }
        }
    }

    /// 通知里的链接、用户、图片：站内帖子、私信和用户在 app 里打开，图片看大图，别的交给系统
    private var contentContext: ContentContext {
        var context = ContentContext(
            openFloor: { _ in },
            openPost: { [onOpenPost] postId, floor in onOpenPost(postId, nil, floor) },
            openUser: onOpenUser,
            openOutside: { [openURL, toasts = model.toasts] in openURL.outside($0, toasts: toasts) },
            openImage: { [$viewing] url, _ in $viewing.wrappedValue = ViewedImage(url: url) },
            toasts: model.toasts,
            uids: [:],
            imageSizes: model.imageSizes,
            blockStates: model.blockStates
        )
        context.openChat = onOpenChat
        return context
    }
}

/// 在看大图的那张
struct ViewedImage: Identifiable {
    let id = UUID()
    let url: String
}
