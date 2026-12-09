import Observation
import SeekXCore
import SeekXData
import SeekXEditor
import SeekXUI

/// 打开的编辑面板：回复这个帖子，或者编辑自己的一层
enum ComposerTarget {
    case reply(EditorSession)
    /// keeper 把这一层的草稿随写随存
    case edit(EditorSession, comment: Comment, keeper: DraftKeeper)

    var session: EditorSession {
        switch self {
        case .reply(let session), .edit(let session, _, _): session
        }
    }
}

/// 回复和编辑楼层（主楼的编辑是整页）：回复用这个帖子的回复草稿，编辑按那一层存草稿。回复草稿第一次打开面板时才从本机读出来
@Observable
final class ReplyComposer {
    private(set) var target: ComposerTarget?
    private(set) var submitting = false

    @ObservationIgnored private let replies: Replies
    @ObservationIgnored private let drafts: Drafts
    @ObservationIgnored private let postId: Int
    @ObservationIgnored private let feed: PostFeed
    @ObservationIgnored private let actions: Work
    @ObservationIgnored private var replyDraft: ReplyDraft?

    init(replies: Replies, drafts: Drafts, postId: Int, feed: PostFeed, actions: Work) {
        self.replies = replies
        self.drafts = drafts
        self.postId = postId
        self.feed = feed
        self.actions = actions
    }

    /// 打开回复草稿
    func compose() {
        openReply { _ in }
    }

    /// 草稿里加上回复 name 在 floor 层的标记再打开，标题仍是"回复帖子"：草稿里可能已经回了好几层
    func reply(floor: Int, name: String) {
        openReply { $0.reply(floor: floor, name: name) }
    }

    /// 草稿里加上这一层的引用再打开
    func quote(_ comment: Comment) {
        openReply { $0.quote(comment) }
    }

    /// 编辑自己的一层：有这一层的草稿就接着改，没有（或者在别处改过了）就从现在的原文开始
    func edit(_ comment: Comment) {
        putAway()
        let text = EditorBuffer()
        let keeper = DraftKeeper(drafts: drafts, target: .edit(commentId: comment.id), title: nil, text: text, original: Draft(title: nil, content: comment.markdown))
        target = .edit(EditorSession(title: "编辑 #\(comment.floor)", text: text, postId: postId, people: feed.uids), comment: comment, keeper: keeper)
    }

    func close() {
        putAway()
        target = nil
    }

    /// 页面要走了：没发出去的马上存
    func flush() {
        replyDraft?.flush()
        if case .edit(_, _, let keeper) = target { keeper.flush() }
    }

    /// 发出去：成功后面板收起，跳到新的那一层（认不出是哪层时重新取最后一页）；没成功时面板留着，原因由页面提示
    func submit() {
        guard let current = target, !submitting else { return }
        let content = current.session.text.text
        submitting = true
        actions.launch { [weak self, replies, postId, feed] in
            defer { self?.submitting = false }
            let floor: Int?
            switch current {
            case .reply:
                floor = try await replies.send(postId: postId, content: content).floor
                self?.replyDraft?.sent()
            case .edit(_, let comment, let keeper):
                _ = try await replies.editComment(comment.id, content: content)
                keeper.sent()
                floor = comment.floor
            }
            self?.target = nil
            if let floor { feed.reloadFloor(floor) } else { feed.reloadEnd() }
        }
    }

    private func openReply(_ prepare: (ReplyDraft) -> Void) {
        putAway()
        let draft = replyDraft ?? ReplyDraft(drafts: drafts, postId: postId)
        replyDraft = draft
        prepare(draft)
        target = .reply(EditorSession(title: "回复帖子", text: draft.text, postId: postId, people: feed.uids))
    }

    /// 面板里正在写的马上存，编辑的那一层之后不再存
    private func putAway() {
        switch target {
        case .reply: replyDraft?.flush()
        case .edit(_, _, let keeper): keeper.close()
        case nil: break
        }
    }
}
