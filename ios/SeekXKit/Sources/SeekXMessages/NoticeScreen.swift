import SeekXCore
import SeekXData
import SeekXEditor
import SeekXUI
import SwiftUI

/// 一个通知列表：列表里第一次见到的没看过的通知记成新的、标为已读，有新通知时先只显示新的；评论可以直接回复和点赞
final class NoticeModel: ObservableObject {
    let toasts: ToastState
    let imageSizes = ImageSizes()
    let blockStates = BlockStates()

    /// 站点收下了赞的评论，和发出去、站点还没回话的
    @Published private(set) var upvoted: Set<Int> = []
    @Published private(set) var upvoting: Set<Int> = []

    /// 第一次没取到的原因，已经有内容时只提示一句
    @Published private(set) var error: String?

    /// 正在回复的那条评论，和回复用的编辑面板；没在回复时为 nil
    @Published private(set) var replyTo: CommentNotice?
    @Published private(set) var editor: EditorSession?
    @Published private(set) var sending = false
    /// 回复时上传图片、插入投票和收款码
    let editorTools: EditorTools

    /// 这一页开着时见到的还没看过的通知
    @Published private var fresh: Set<Int> = []

    /// 用户点了"查看历史消息"或者下拉过
    @Published private var showingAll = false

    let tab: NoticeTab
    private let notices: Notices
    private let reactions: Reactions
    private let replies: Replies
    private let drafts: Drafts
    private let actions: Work

    /// 正在回复的帖子的回复草稿，和在帖子页回复这个帖子是同一份
    private var replyDraft: ReplyDraft?

    /// 这一页现在给哪个账号看，换了账号时新旧通知、点过的赞都从头算
    private var owner: Int?

    init(forum: Forum, tab: NoticeTab) {
        self.tab = tab
        notices = forum.notices
        reactions = forum.reactions
        replies = forum.replies
        drafts = forum.drafts
        editorTools = EditorTools(forum: forum)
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
        if all == nil { Task { await load() } }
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
        await load()
    }

    /// 重新取通知
    func load() async {
        error = nil
        do {
            try await notices.refresh()
        } catch is CancellationError {
            return
        } catch {
            if all == nil { self.error = error.userMessage } else { toasts.show(.failed(error.userMessage)) }
        }
    }

    func showAll() {
        showingAll = true
    }

    /// 回复这条评论：用这个帖子的回复草稿，后面接上回复这一层的标记
    func startReply(_ comment: CommentNotice) {
        guard let name = comment.user.name else { return toasts.show(.hint("不知道这条评论作者的名字，不能回复")) }
        let postId = comment.floor.postId
        let draft: ReplyDraft
        if let current = replyDraft, current.postId == postId {
            draft = current
        } else {
            replyDraft?.flush()
            draft = ReplyDraft(drafts: drafts, postId: postId)
            replyDraft = draft
        }
        draft.reply(floor: comment.floor.floor, name: name)
        replyTo = comment
        editor = EditorSession(title: "回复 \(name)", text: draft.text, postId: postId, people: comment.user.uid.map { [name: $0] } ?? [:])
    }

    /// 收起回复面板，没发出去的马上存
    func closeReply() {
        editor = nil
        replyDraft?.flush()
    }

    /// 发出回复：成功后面板收起并提示；没成功时面板留着，原因由页面提示
    func sendReply() {
        guard let target = replyTo, let draft = replyDraft, !sending else { return }
        sending = true
        let panel = editor?.id
        let content = draft.text.text
        actions.launch { [weak self, replies] in
            defer { self?.sending = false }
            _ = try await replies.send(postId: target.floor.postId, content: content)
            draft.sent(content)
            if self?.editor?.id == panel { self?.editor = nil }
            self?.toasts.show(.done("已回复 \(nameOrUid(target.user.name, target.user.uid))"))
        }
    }

    /// 页面要走了：没发出去的马上存
    func flush() {
        replyDraft?.flush()
    }

    /// 给这条评论点赞：站点收下了才标成已赞，没收下时不变
    func upvote(_ comment: CommentNotice) {
        let id = comment.commentId
        guard !upvoted.contains(id), !upvoting.contains(id) else { return }
        upvoting.insert(id)
        actions.launch { [weak self, reactions] in
            defer { self?.upvoting.remove(id) }
            _ = try await reactions.react(commentId: id, reaction: .upvote)
            self?.upvoted.insert(id)
        }
    }
}

/// 一个通知列表：点一条打开帖子并跳到那一层，只显示新通知时下面是"查看历史消息"
public struct NoticeScreen: View {
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var floors: FloorSnippets
    @ObservedObject private var notices: Notices
    private let onBack: () -> Void
    private let onOpenPost: (_ postId: Int, _ title: String?, _ floor: Int?) -> Void
    private let onOpenUser: OpenUser
    private let onOpenChat: (_ uid: Int) -> Void
    private let onOpenLottery: (LotteryDraw) -> Void
    @StateObject private var model: NoticeModel
    @State private var scrolled = false
    @State private var viewing: ViewedImage?
    @Environment(\.openURL) private var openURL

    public init(
        forum: Forum,
        tab: NoticeTab,
        onBack: @escaping () -> Void,
        onOpenPost: @escaping (_ postId: Int, _ title: String?, _ floor: Int?) -> Void,
        onOpenUser: @escaping OpenUser,
        onOpenChat: @escaping (_ uid: Int) -> Void,
        onOpenLottery: @escaping (LotteryDraw) -> Void
    ) {
        sessionStore = forum.sessionStore
        floors = forum.notices.floors
        notices = forum.notices
        self.onBack = onBack
        self.onOpenPost = onOpenPost
        self.onOpenUser = onOpenUser
        self.onOpenChat = onOpenChat
        self.onOpenLottery = onOpenLottery
        _model = StateObject(wrappedValue: NoticeModel(forum: forum, tab: tab))
    }

    public var body: some View {
        EditorScaffold(
            session: model.editor,
            tools: model.editorTools,
            submitting: model.sending,
            onSubmit: model.sendReply,
            onClose: model.closeReply,
            toasts: model.toasts
        ) { covered in
            VStack(spacing: 0) {
                TopBar(lined: scrolled) {
                    Text(model.tab.title).textStyle(.titleLarge).lineLimit(1)
                } navigation: {
                    BackButton(action: onBack)
                }
                content(covered: covered)
            }
            .background(Theme.surface)
        }
        .modal(item: $viewing) { ImageViewer(url: $0.url) }
        .task(id: sessionStore.session.user?.uid) { model.open(for: sessionStore.session.user?.uid) }
        .onAppear(perform: model.see)
        .onChange(of: model.all) { _ in model.see() }
        .onDisappear { model.flush() }
    }

    /// 通知列表；covered 是回复面板和键盘盖住页面底部多高，列表的末尾能往上滚出这么多
    @ViewBuilder
    private func content(covered: CGFloat) -> some View {
        let contents = floors.contents
        let context = contentContext
        RefreshScroll(scrolled: $scrolled, refresh: model.pull) { _ in
            if let shown = model.shown {
                if shown.isEmpty {
                    StatusView(icon: Image(icon: .notifications), title: "还没有通知").fillsScrollViewport()
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.element.key) { index, notice in
                            NoticeRowView(
                                notice: notice,
                                contents: contents,
                                upvoted: model.upvoted,
                                upvoting: model.upvoting,
                                context: context,
                                onOpenPost: onOpenPost,
                                onReply: model.startReply,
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
                    .padding(.bottom, covered)
                }
            } else if let error = model.error {
                StatusView(icon: Image(icon: .warning), title: "加载失败", detail: error, action: StatusAction("重试") { Task { await model.load() } })
                    .fillsScrollViewport()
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
        context.openLottery = onOpenLottery
        return context
    }
}

/// 在看大图的那张
struct ViewedImage: Identifiable {
    let id = UUID()
    let url: String
}
