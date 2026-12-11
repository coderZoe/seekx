import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 首页在看什么：分区（nil 是全部）和排序
struct HomeView: Hashable {
    var category: SeekXCore.Category?
    var sort = Sort.replyTime
}

/// 首页：在看什么、它的帖子，和第一页最上面轮流显示的置顶帖
@Observable
final class HomeModel {
    private(set) var view = HomeView()
    private(set) var rotating: [PostSummary] = []
    @ObservationIgnored private(set) var posts: PagedList<PostSummary, Int>!
    @ObservationIgnored private let forum: Forum
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var watchingSections: Task<Void, Never>?

    init(forum: Forum) {
        self.forum = forum
        posts = PagedList(id: \.id, errorText: { $0.userMessage }) { [weak self] page in
            guard let current = self?.view else { throw CancellationError() }
            let result = try await forum.posts.list(category: current.category?.key, sort: current.sort, page: page)
            if page == nil { self?.rotating = result.rotating }
            return (result.items, result.next)
        }
        // 登录或退出后重新取
        watching = Task { [weak self] in
            for await _ in forum.login.changes() {
                self?.posts.reload()
            }
        }
        // 首页显示的版块改了，正在看"全部"时重新取
        watchingSections = Task { [weak self] in
            for await _ in forum.homeSections.changes() {
                if self?.view.category == nil { self?.posts.reload() }
            }
        }
    }

    isolated deinit {
        watching?.cancel()
        watchingSections?.cancel()
    }

    func selectCategory(_ category: SeekXCore.Category?) {
        guard category?.key != view.category?.key else { return }
        show(HomeView(category: category, sort: view.sort))
    }

    func selectSort(_ sort: Sort) {
        guard sort != view.sort else { return }
        show(HomeView(category: view.category, sort: sort))
    }

    /// 换成看 next，从第一页重新取
    private func show(_ next: HomeView) {
        view = next
        rotating = []
        posts.restart()
    }
}

/// 首页：顶栏是分区抽屉的入口、当前分区和排序，登录着时右边是搜索（onSearch 由外壳盖上 `HomeSearch`），下面是帖子列表；
/// reselected 在又点了底部栏这一格时变，列表回到顶部并刷新；正在看的分区（"全部"时为 nil）每换一次交给 onCategory，发帖时先选好它
public struct HomeScreen: View {
    private let forum: Forum
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var categories: Categories
    @ObservedObject private var history: History
    private let toasts: ToastState
    private let onCategory: (String?) -> Void
    private let onSearch: () -> Void
    private let onOpenPost: (PostSummary) -> Void
    private let reselected: Int
    @State private var model: HomeModel
    @State private var drawerOpen = false
    @State private var scrolled = false

    public init(
        forum: Forum,
        toasts: ToastState,
        reselected: Int,
        onCategory: @escaping (String?) -> Void,
        onSearch: @escaping () -> Void,
        onOpenPost: @escaping (PostSummary) -> Void
    ) {
        self.forum = forum
        sessionStore = forum.sessionStore
        categories = forum.categories
        history = forum.history
        self.toasts = toasts
        self.onCategory = onCategory
        self.onSearch = onSearch
        self.reselected = reselected
        self.onOpenPost = onOpenPost
        _model = State(initialValue: HomeModel(forum: forum))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(centered: false, lined: scrolled) {
                SortedTitle(title: model.view.category?.name ?? "全部", sort: model.view.sort, afterButton: true, onSelect: model.selectSort)
            } navigation: {
                PlainIconButton("选择分区") { drawerOpen = true } content: { Image(icon: .menu) }
            } actions: {
                if case .loggedIn = sessionStore.session {
                    PlainIconButton("搜索", action: onSearch) { Image(icon: .search) }
                }
            }
            PostList(
                posts: model.posts,
                rotating: model.rotating,
                filter: forum.postFilter,
                marked: history.marked,
                reselected: reselected,
                scrolled: $scrolled,
                onOpenPost: onOpenPost,
                onBlock: { blockPost($0, in: forum.blockedPosts, toasts: toasts) }
            )
            .id(model.view)
        }
        .background(Theme.surface)
        .modal(isPresented: $drawerOpen) {
            CategoryDrawer(categories: categories.all, selected: model.view.category, onSelect: model.selectCategory)
        }
        .retriesBlockList(forum.blocks)
        .onAppear { onCategory(model.view.category?.key) }
        .onChange(of: model.view.category?.key, perform: onCategory)
    }
}

/// 标题离左边的按钮多远；左边没有按钮时离顶栏的边多远，加上顶栏自己的留白共 16
private let titleAfterButton: CGFloat = 4
private let titleAlone: CGFloat = 12

extension Sort {
    var label: String {
        switch self {
        case .replyTime: "新评论"
        case .postTime: "新帖子"
        }
    }
}

/// 帖子列表页顶栏的标题：名字后面跟着排序菜单（新评论、新帖子）；afterButton 为 true 时左边有按钮（分区菜单、返回）
struct SortedTitle: View {
    let title: String
    let sort: Sort
    let afterButton: Bool
    let onSelect: (Sort) -> Void
    @State private var open = false

    var body: some View {
        HStack(spacing: 0) {
            Text(title).textStyle(.headlineSmall).lineLimit(1)
            Button { open = true } label: {
                HStack(spacing: 0) {
                    Text(sort.label).textStyle(.labelLarge)
                    Image(icon: .dropDown)
                }
                .foregroundStyle(Theme.onSurfaceVariant)
                .padding(.leading, 8)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plainFade)
            .popupMenu(isPresented: $open) {
                ForEach(Sort.allCases, id: \.self) { option in
                    PopupMenuItem(option.label, checked: option == sort) { onSelect(option) }
                }
            }
            .padding(.leading, 8)
        }
        .padding(.leading, afterButton ? titleAfterButton : titleAlone)
    }
}
