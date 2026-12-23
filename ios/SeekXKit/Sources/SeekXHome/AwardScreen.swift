import Combine
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 推荐阅读：排序和帖子，登录或退出后重新取
final class AwardModel: ObservableObject {
    @Published private(set) var sort = Sort.replyTime
    private(set) var posts: PagedList<PostSummary, Int>!
    private var watching: Task<Void, Never>?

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

/// 推荐阅读：站点的精品帖，和首页一样的帖子列表，能换排序、左滑屏蔽；放在底部栏首页右边那一格，提示交给外面显示（挨着底部栏）
public struct AwardScreen: View {
    private let forum: Forum
    @ObservedObject private var history: History
    private let toasts: ToastState
    private let reselected: Int
    private let onOpenPost: (PostSummary) -> Void
    @StateObject private var model: AwardModel
    @State private var scrolled = false

    /// reselected 在又点了这一格时变，列表回到顶部并刷新
    public init(forum: Forum, toasts: ToastState, reselected: Int, onOpenPost: @escaping (PostSummary) -> Void) {
        self.forum = forum
        history = forum.history
        self.toasts = toasts
        self.reselected = reselected
        self.onOpenPost = onOpenPost
        _model = StateObject(wrappedValue: AwardModel(forum: forum))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(centered: false, lined: scrolled) {
                SortedTitle(title: "推荐阅读", sort: model.sort, afterButton: false, onSelect: model.selectSort)
            }
            PostList(
                posts: model.posts,
                rotating: [],
                filter: forum.postFilter,
                marked: history.marked,
                toasts: toasts,
                reselected: reselected,
                scrolled: $scrolled,
                onOpenPost: onOpenPost,
                onBlock: { blockPost($0, in: forum.blockedPosts, toasts: toasts) }
            )
            .id(model.sort)
        }
        .background(Theme.surface)
        .retriesBlockList(forum.blocks)
    }
}
