import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 推荐阅读：排序和帖子，登录或退出后重新取
@Observable
final class AwardModel {
    private(set) var sort = Sort.replyTime
    @ObservationIgnored private(set) var posts: PagedList<PostSummary, Int>!
    @ObservationIgnored private var watching: Task<Void, Never>?

    init(forum: Forum) {
        posts = PagedList(id: \.id, errorText: { $0.userMessage }) { [weak self] page in
            guard let sort = self?.sort else { throw CancellationError() }
            let result = try await forum.posts.award(sort: sort, page: page)
            return (result.items, result.next)
        }
        watching = Task { [weak self] in
            for await _ in forum.login.changes() {
                self?.posts.reload()
            }
        }
    }

    isolated deinit {
        watching?.cancel()
    }

    /// 换一种排序，从第一页重新取
    func selectSort(_ next: Sort) {
        guard next != sort else { return }
        sort = next
        posts.restart()
    }
}

/// 推荐阅读：站点的精品帖，和首页一样的帖子列表，能换排序、左滑屏蔽。平时放在底部栏首页右边那一格；那一格放了邮箱时从快捷功能打开，是带返回键的一页
public struct AwardScreen: View {
    private let forum: Forum
    @ObservedObject private var history: History
    /// 放在底部栏里时提示交给外面显示（挨着底部栏）；为 nil 时（单独一页）显示在这一页上
    private let outerToasts: ToastState?
    private let reselected: Int
    private let onBack: (() -> Void)?
    private let onOpenPost: (PostSummary) -> Void
    @State private var model: AwardModel
    @State private var ownToasts = ToastState()
    @State private var scrolled = false

    /// 放在底部栏里：reselected 在又点了这一格时变，列表回到顶部并刷新
    public init(forum: Forum, toasts: ToastState, reselected: Int, onOpenPost: @escaping (PostSummary) -> Void) {
        self.init(forum: forum, outerToasts: toasts, reselected: reselected, onBack: nil, onOpenPost: onOpenPost)
    }

    /// 从快捷功能打开的一页
    public init(forum: Forum, onBack: @escaping () -> Void, onOpenPost: @escaping (PostSummary) -> Void) {
        self.init(forum: forum, outerToasts: nil, reselected: 0, onBack: onBack, onOpenPost: onOpenPost)
    }

    private init(forum: Forum, outerToasts: ToastState?, reselected: Int, onBack: (() -> Void)?, onOpenPost: @escaping (PostSummary) -> Void) {
        self.forum = forum
        history = forum.history
        self.outerToasts = outerToasts
        self.reselected = reselected
        self.onBack = onBack
        self.onOpenPost = onOpenPost
        _model = State(initialValue: AwardModel(forum: forum))
    }

    public var body: some View {
        let toasts = outerToasts ?? ownToasts
        VStack(spacing: 0) {
            TopBar(centered: false, lined: scrolled) {
                SortedTitle(title: "推荐阅读", sort: model.sort, afterButton: onBack != nil, onSelect: model.selectSort)
            } navigation: {
                if let onBack { BackButton(action: onBack) }
            }
            PostList(
                posts: model.posts,
                rotating: [],
                filter: forum.postFilter,
                marked: history.marked,
                reselected: reselected,
                scrolled: $scrolled,
                onOpenPost: onOpenPost,
                onBlock: { blockPost($0, in: forum.blockedPosts, toasts: toasts) }
            )
            .id(model.sort)
        }
        .background(Theme.surface)
        .overlay {
            if outerToasts == nil { ToastHost(ownToasts) }
        }
        .retriesBlockList(forum.blocks)
    }
}
