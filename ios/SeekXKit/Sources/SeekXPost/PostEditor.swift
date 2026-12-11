import Observation
import SeekXCore
import SeekXData
import SeekXEditor
import SeekXUI
import SwiftUI

/// 一次编辑主楼：标题、正文和阅读限制，originalLimit 是打开时的阅读限制；sent 是已经发出去了，编辑页自己收起
@Observable
final class PostEditing {
    let comment: Comment
    let title: EditorBuffer
    let session: EditorSession
    let originalLimit: ReadLimit?
    var readLimit: ReadLimit?
    fileprivate(set) var sent = false
    @ObservationIgnored let keeper: DraftKeeper

    init(comment: Comment, title: EditorBuffer, session: EditorSession, originalLimit: ReadLimit?, keeper: DraftKeeper) {
        self.comment = comment
        self.title = title
        self.session = session
        self.originalLimit = originalLimit
        readLimit = originalLimit
        self.keeper = keeper
    }
}

/// 编辑主楼的整页，照网页能改标题、正文和阅读限制（选项跟着我的等级）；草稿按这一层存，标题一起存；改成私有前先确认扣费
@Observable
final class PostEditor {
    private(set) var editing: PostEditing?
    private(set) var submitting = false
    let fee = FeeConfirm()
    let toasts: ToastState

    @ObservationIgnored private let replies: Replies
    @ObservationIgnored private let drafts: Drafts
    @ObservationIgnored private let newPosts: NewPosts
    @ObservationIgnored private let postId: Int
    @ObservationIgnored private let feed: PostFeed
    @ObservationIgnored private let sending: Work

    init(replies: Replies, drafts: Drafts, newPosts: NewPosts, postId: Int, feed: PostFeed) {
        self.replies = replies
        self.drafts = drafts
        self.newPosts = newPosts
        self.postId = postId
        self.feed = feed
        let toasts = ToastState()
        self.toasts = toasts
        sending = Work { toasts.show(.failed($0.userMessage)) }
    }

    /// 打开编辑：有主楼的草稿就接着改，没有（或者在别处改过了）就从现在的标题和正文开始
    func open(_ comment: Comment) {
        let content = feed.content
        guard let currentTitle = content.title else { return }
        let title = EditorBuffer()
        let text = EditorBuffer()
        let keeper = DraftKeeper(drafts: drafts, target: .edit(commentId: comment.id), title: title, text: text, original: Draft(title: currentTitle, content: comment.markdown))
        let session = EditorSession(title: "", text: text, postId: postId, people: feed.uids)
        editing = PostEditing(comment: comment, title: title, session: session, originalLimit: content.readLimit, keeper: keeper)
    }

    /// 编辑页收起了：没发出去的马上存，之后不再存
    func close() {
        editing?.keeper.close()
        editing = nil
    }

    /// 页面要走了：没发出去的马上存
    func flush() {
        editing?.keeper.flush()
    }

    func submit() {
        guard let current = editing, !submitting else { return }
        if let problem = NodeSeek.editPostProblem(title: current.title.text) {
            toasts.show(.hint(problem))
            return
        }
        fee.check(NodeSeek.editPostFee(before: current.originalLimit, after: current.readLimit)) { [weak self] in self?.send(current) }
    }

    private func send(_ current: PostEditing) {
        submitting = true
        sending.launch { [weak self, replies, postId, feed] in
            defer { self?.submitting = false }
            _ = try await replies.editPost(postId, title: current.title.text, readLimit: current.readLimit, content: current.session.text.text)
            current.keeper.sent()
            current.sent = true
            feed.reloadFloor(current.comment.floor)
        }
    }
}

/// 编辑主楼的整页：标题填好原来的，光标在正文末尾，工具栏上方是阅读限制的胶囊
struct PostEditPage: View {
    let editor: PostEditor
    let editing: PostEditing
    let tools: EditorTools
    /// 能选的阅读限制跟着登录的账号的等级
    @ObservedObject var sessionStore: SessionStore

    var body: some View {
        EditorPage(
            session: editing.session,
            title: editing.title,
            tools: tools,
            submitting: editor.submitting,
            sent: editing.sent,
            onSubmit: editor.submit,
            toasts: editor.toasts,
            startFocus: .content
        ) {
            PostOptionRow {
                ReadLimitChip(readLimit: editing.readLimit, readLimits: NodeSeek.readLimitChoices(myLevel: sessionStore.session.level)) { editing.readLimit = $0 }
            }
        }
        .feeAlert(editor.fee)
    }
}
