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

/// 首页：在看什么和它的帖子
@Observable
final class HomeModel {
    private(set) var view = HomeView()
    @ObservationIgnored private(set) var posts: PagedList<PostSummary, Int>!
    @ObservationIgnored private let forum: Forum
    @ObservationIgnored private var watching: Task<Void, Never>?

    init(forum: Forum) {
        self.forum = forum
        posts = PagedList(id: \.id, errorText: { $0.userMessage }) { [weak self] page in
            guard let self else { throw CancellationError() }
            let current = view
            let result = try await forum.posts.list(category: current.category?.key, sort: current.sort, page: page)
            return (result.items, result.next)
        }
        // 登录或退出后重新取
        watching = Task { [weak self] in
            for await _ in forum.login.changes() {
                self?.posts.reload()
            }
        }
    }

    isolated deinit {
        watching?.cancel()
    }

    func selectSort(_ sort: Sort) {
        guard sort != view.sort else { return }
        view.sort = sort
        posts.restart()
    }
}

/// 首页：顶栏是当前分区和排序，下面是帖子列表；reselected 在又点了底部栏这一格时变，列表回到顶部并刷新
public struct HomeScreen: View {
    private let onOpenPost: (PostSummary) -> Void
    private let reselected: Int
    @State private var model: HomeModel

    public init(forum: Forum, reselected: Int, onOpenPost: @escaping (PostSummary) -> Void) {
        self.reselected = reselected
        self.onOpenPost = onOpenPost
        _model = State(initialValue: HomeModel(forum: forum))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(centered: false) {
                SortedTitle(title: model.view.category?.name ?? "全部", sort: model.view.sort, afterButton: false, onSelect: model.selectSort)
            }
            PostList(posts: model.posts, onOpenPost: onOpenPost, reselected: reselected)
                .id(model.view)
        }
        .background(Theme.surface)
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
