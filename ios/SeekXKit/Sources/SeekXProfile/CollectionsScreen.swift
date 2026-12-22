import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 我收藏的帖子，是站点上的收藏，和网页同步。站点只给标题和阅读等级，每条就显示这两样。下拉刷新从第 1 页重新取
public struct CollectionsScreen: View {
    @ObservedObject private var history: History
    private let onBack: () -> Void
    private let onOpenPost: (_ postId: Int, _ title: String?) -> Void
    @StateObject private var posts: PagedList<MemberPost, Int>
    @State private var scrolled = false
    @State private var toasts = ToastState()

    public init(forum: Forum, onBack: @escaping () -> Void, onOpenPost: @escaping (_ postId: Int, _ title: String?) -> Void) {
        history = forum.history
        self.onBack = onBack
        self.onOpenPost = onOpenPost
        _posts = StateObject(wrappedValue: PagedList(id: \.postId, errorText: { $0.userMessage }) { [collections = forum.collections] page in
            let result = try await collections.posts(page)
            return (result.items, result.next)
        })
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled) {
                Text("收藏").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: { await posts.refresh(toasts: toasts) }) { _ in
                MemberPostList(list: posts, emptyText: "还没有收藏", marked: history.marked) { onOpenPost($0.postId, $0.title) }
            }
        }
        .background(Theme.surface)
        .overlay { ToastHost(toasts) }
    }
}
