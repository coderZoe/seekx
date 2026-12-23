import Combine
import SeekXCore
import SeekXData
import SeekXEditor
import SeekXUI
import SwiftUI

/// 发出去的新帖：postId 认不出时为 nil
struct PublishedPost {
    let postId: Int?
    let title: String
}

/// 发帖页：标题和正文接着这个账号的发帖草稿写，板块先选 categoryKey（首页正在看的分区），点发布照网页的顺序检查再发
final class NewPostModel: ObservableObject {
    let title: EditorBuffer
    /// 编辑的正文：顶栏不写标题，新帖还没有 ID
    let session: EditorSession
    /// 选中的板块的代号，在能发帖的板块里找到才算选了
    @Published var categoryKey: String?
    @Published var readLimit: ReadLimit?
    /// 发内版前的扣费确认
    let fee = FeeConfirm()
    let toasts: ToastState
    /// 上传图片、插入投票和收款码
    let editorTools: EditorTools
    /// 发出去以后不为 nil，页面收起并打开新帖子
    @Published private(set) var published: PublishedPost?
    @Published private(set) var submitting = false

    private let newPosts: NewPosts
    private let categories: Categories
    private let keeper: DraftKeeper
    private let work: Work

    init(forum: Forum, categoryKey: String?) {
        newPosts = forum.newPosts
        categories = forum.categories
        let title = EditorBuffer()
        let content = EditorBuffer()
        self.title = title
        session = EditorSession(title: "", text: content, postId: nil)
        self.categoryKey = categoryKey
        editorTools = EditorTools(forum: forum)
        keeper = DraftKeeper(drafts: forum.drafts, target: .newPost, title: title, text: content, original: nil)
        let toasts = ToastState()
        self.toasts = toasts
        work = Work { toasts.show(.failed($0.userMessage)) }
    }

    /// 能发帖的板块，还不知道有哪些板块时是空的
    var postable: [SeekXCore.Category] { categories.postable }

    /// 选中的板块
    var category: SeekXCore.Category? { postable.first { $0.key == categoryKey } }

    /// 还不知道有哪些板块时取一页，页面出现和打开选板块的面板时调
    func prepare() {
        work.launch { [newPosts] in try await newPosts.prepare() }
    }

    func submit() {
        guard !submitting else { return }
        let chosen = category
        if let problem = NodeSeek.newPostProblem(title: title.text, category: chosen) {
            toasts.show(.hint(problem))
            return
        }
        guard let chosen else { return }
        fee.check(NodeSeek.newPostFee(chosen)) { [weak self] in self?.publish(chosen) }
    }

    /// 页面要走了：没发出去的马上存
    func flush() {
        keeper.flush()
    }

    private func publish(_ category: SeekXCore.Category) {
        submitting = true
        let sentTitle = title.text
        let content = session.text.text
        let readLimit = readLimit
        work.launch { [weak self, newPosts, keeper] in
            defer { self?.submitting = false }
            let postId = try await newPosts.publish(title: sentTitle, category: category, readLimit: readLimit, content: content)
            keeper.sent()
            self?.published = PublishedPost(postId: postId, title: sentTitle)
        }
    }
}

/// 发帖页，放在 `risingPage` 里：标题、正文，工具栏上方是板块和阅读限制两枚胶囊，光标先在标题上；
/// 发出去以后落下去，认得出新帖的 ID 时调 onPublished 打开它
public struct NewPostScreen: View {
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var categories: Categories
    private let onPublished: (_ postId: Int, _ title: String) -> Void
    @StateObject private var model: NewPostModel
    @State private var picking = false

    /// category 是先选好的板块（首页正在看的分区），没有时为 nil
    public init(forum: Forum, category: String?, onPublished: @escaping (_ postId: Int, _ title: String) -> Void) {
        sessionStore = forum.sessionStore
        categories = forum.categories
        self.onPublished = onPublished
        _model = StateObject(wrappedValue: NewPostModel(forum: forum, categoryKey: category))
    }

    public var body: some View {
        let model = model
        EditorPage(
            session: model.session,
            title: model.title,
            tools: model.editorTools,
            submitting: model.submitting,
            sent: model.published != nil,
            afterSent: { [onPublished] in
                if let published = model.published, let postId = published.postId { onPublished(postId, published.title) }
            },
            onSubmit: model.submit,
            toasts: model.toasts,
            startFocus: .title
        ) {
            PostOptions(
                category: model.category,
                readLimit: model.readLimit,
                readLimits: NodeSeek.readLimitChoices(myLevel: sessionStore.session.level),
                onPickCategory: {
                    model.prepare()
                    picking = true
                },
                onReadLimit: { model.readLimit = $0 }
            )
        }
        .modal(isPresented: $picking) {
            CategoryPanel(categories: model.postable, selected: model.categoryKey) { model.categoryKey = $0.key }
        }
        .feeAlert(model.fee)
        .task { model.prepare() }
        .onDisappear { model.flush() }
    }
}
