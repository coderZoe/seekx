import Combine
import SeekXCore
import SeekXData
import SeekXEditor
import SeekXUI

/// 帖子页：楼层数据、只看楼主、表态和收藏、投票、收款码和付款、回复和编辑、交易风险提醒、页面自己的提示、正文图片的尺寸和块的展开选中；
/// 第一次取到内容时记进浏览历史、查要不要风险提醒
final class PostModel: ObservableObject {
    let feed: PostFeed
    let onlyOp: OnlyOp
    let reactions: PostReactions
    let votes: PostVotes
    let payments: PostPayments
    let riskAlert: PostRiskAlert
    let composer: ReplyComposer
    let postEditor: PostEditor
    let privacy: PostPrivacy
    let toasts: ToastState
    let editorTools: EditorTools
    let imageSizes = ImageSizes()
    let blockStates = BlockStates()

    private let forum: Forum
    private let actions: Work
    private let postId: Int
    private var opened = false
    private var recorded = false

    /// 帖子页读这几部分：楼层、只看楼主、表态、投票、付款、风险提示、回复、编辑主楼，哪一部分变了这里跟着通知
    private var parts: AnyCancellable?

    init(forum: Forum, postId: Int, title: String?, commentCount: Int?) {
        self.forum = forum
        self.postId = postId
        let toasts = ToastState()
        self.toasts = toasts
        let feed = PostFeed(posts: forum.posts, postId: postId, title: title, listedCount: commentCount) { [blocks = forum.blocks, settings = forum.settings] comment in
            FloorVisibility(blocks: blocks.list, folding: settings.blockedReplies == .folded, unfolded: []).listed(comment)
        } notify: { toasts.show($0) }
        self.feed = feed
        onlyOp = OnlyOp(feed: feed)
        let actions = Work { toasts.show(.failed($0.userMessage)) }
        self.actions = actions
        reactions = PostReactions(reactions: forum.reactions, collections: forum.collections, postId: postId, feed: feed, actions: actions) { toasts.show($0) }
        votes = PostVotes(votes: forum.votes, actions: actions)
        payments = PostPayments(payments: forum.payments)
        riskAlert = PostRiskAlert(levels: forum.levels)
        composer = ReplyComposer(replies: forum.replies, drafts: forum.drafts, postId: postId, feed: feed, actions: actions)
        postEditor = PostEditor(replies: forum.replies, drafts: forum.drafts, postId: postId, feed: feed)
        privacy = PostPrivacy(replies: forum.replies, postId: postId, feed: feed, actions: actions) { toasts.show($0) }
        editorTools = EditorTools(forum: forum)
        parts = Publishers.MergeMany(
            feed.objectWillChange, onlyOp.objectWillChange, reactions.objectWillChange, votes.objectWillChange,
            payments.objectWillChange, riskAlert.objectWillChange, composer.objectWillChange, postEditor.objectWillChange
        )
        .sink { [weak self] in self?.objectWillChange.send() }
    }


    /// 能不能回复、引用、编辑：照网页，锁了的帖子只有管理员能
    var writable: Bool {
        !feed.content.locked || forum.sessionStore.session.user?.admin == true
    }

    /// 帖子是我发的，并且还能编辑
    var ownPost: Bool {
        writable && forum.sessionStore.session.isMe(feed.content.op?.uid)
    }

    /// 这一层是不是现在登录的账号发的，是的话能编辑，不能回复
    func isMine(_ comment: Comment) -> Bool {
        forum.sessionStore.session.isMe(comment.author.user.uid)
    }

    func quote(_ comment: Comment) {
        named(comment, "引用") { _ in composer.quote(comment) }
    }

    func reply(_ comment: Comment) {
        named(comment, "回复") { composer.reply(floor: comment.floor, name: $0) }
    }

    /// 主楼是整页编辑，别的楼层是编辑面板
    func edit(_ comment: Comment) {
        if comment.floor == 0 { postEditor.open(comment) } else { composer.edit(comment) }
    }

    /// 右上角菜单里的编辑帖子：主楼还没取到时先取
    func editPost() {
        actions.launch { [weak self, feed] in
            let main = try await feed.mainFloor()
            self?.postEditor.open(main)
        }
    }

    /// 页面要走了：没发出去的马上存
    func flushDrafts() {
        composer.flush()
        postEditor.flush()
    }

    /// 回复和引用要在草稿里写上这一层作者的名字，不知道名字时提示一句
    private func named(_ comment: Comment, _ action: String, then: (String) -> Void) {
        if let name = comment.author.user.name { then(name) } else { toasts.show(.hint("不知道这一层作者的名字，不能\(action)")) }
    }

    /// 打开帖子，只在第一次显示时取：从后面打开的页面返回时不重新取
    func open(floor: Int?) {
        guard !opened else { return }
        opened = true
        feed.open(floor: floor)
    }

    /// 用户要跳到本帖的某一层；只看楼主时不能跳，提示一句
    func jumpTo(_ floor: Int) {
        if onlyOp.on {
            toasts.show(.hint("只看楼主时不能跳楼层"))
        } else {
            feed.jumpTo(floor)
        }
    }

    /// 屏幕上出现了这些楼层：我是楼主时，这些楼层里回复我的通知算看过了（`Notices.floorsSeen`）
    func floorsSeen(_ floors: [Comment]) {
        forum.notices.floorsSeen(op: feed.content.op?.uid, floors: floors)
    }

    /// 取到了内容：第一次时记进浏览历史，查要不要风险提醒
    func contentLoaded() {
        recordVisit()
        riskAlert.check(feed.content)
    }

    private func recordVisit() {
        let content = feed.content
        guard !recorded, content.loaded, let title = content.title else { return }
        recorded = true
        forum.history.record(postId: postId, title: title, category: content.categoryName, readLimit: content.readLimit, op: content.op)
    }
}
