import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let historyChipHeight: CGFloat = 34
private let trashIcon: CGFloat = 20

/// 垃圾桶按钮比图标大出来的一边，往右挪这么多，图标和下面的条目右边对齐
private let trashOverhang: CGFloat = 14

/// 首页搜索：用页面底色盖住整个首页（连底部栏）的一层，由放首页的外壳盖上去，出现和收起用 `fade`；关掉时整层去掉，下次打开是新的。
/// 上面是返回和搜索框，框左边选搜什么（先分帖子和用户，帖子再分分区）；下面打字时是搜索历史，搜出来以后是帖子（过滤、标看过、左滑屏蔽和首页列表一样）或人。
/// 登录、退出或换账号时收起
public struct HomeSearch: View {
    /// 搜索层出现和收起时淡入淡出
    public static let fade = Animation.easeInOut(duration: 0.2)

    private let forum: Forum
    @ObservedObject private var categories: Categories
    @ObservedObject private var searchHistory: SearchHistory
    @ObservedObject private var history: History
    private let toasts: ToastState
    private let onOpenPost: (PostSummary) -> Void
    private let onOpenProfile: (MemberSummary) -> Void
    private let onClose: () -> Void
    @StateObject private var model: SearchModel
    @FocusState private var focused: Bool

    public init(
        forum: Forum,
        toasts: ToastState,
        onOpenPost: @escaping (PostSummary) -> Void,
        onOpenProfile: @escaping (MemberSummary) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.forum = forum
        categories = forum.categories
        searchHistory = forum.searchHistory
        history = forum.history
        self.toasts = toasts
        self.onOpenPost = onOpenPost
        self.onOpenProfile = onOpenProfile
        self.onClose = onClose
        _model = StateObject(wrappedValue: SearchModel(forum: forum))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(centered: false) {
                SearchField(query: Binding(get: { model.input }, set: { model.edit($0) }), placeholder: "搜索", focused: $focused, onSearch: model.submit) {
                    ScopeSwitch(scope: model.scope, categories: categories.all, searchable: categories.searchable, onChoose: model.choose)
                }
            } navigation: {
                BackButton(label: "退出搜索", action: back)
            }
            results
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(Theme.surface)
        .overlay { ToastHost(toasts) }
        .onAppear { focused = true }
        // 看着结果时点回框里：回到打字
        .onChange(of: focused) { now in
            if now, model.shown != nil { model.backToTyping() }
        }
        .onChange(of: model.shown) { now in
            if now != nil { focused = false }
        }
        .task {
            for await _ in forum.login.changes() { onClose() }
        }
    }

    @ViewBuilder
    private var results: some View {
        switch model.shown?.scope {
        case nil:
            SearchHistoryPanel(
                entries: searchHistory.entries,
                categories: categories.all,
                editing: $model.editingHistory,
                onPick: model.pick,
                onRemove: model.removeHistory,
                onClear: model.clearHistory
            )
        case .posts:
            PostList(
                posts: model.posts,
                rotating: [],
                filter: forum.postFilter,
                marked: history.marked,
                refreshable: false,
                highlight: model.shown?.query,
                scrolled: .constant(false),
                onOpenPost: onOpenPost,
                onBlock: { blockPost($0, in: forum.blockedPosts, toasts: toasts) }
            )
            .id(model.shown)
        case .users:
            MemberResults(members: model.members, loading: model.membersLoading, error: model.membersError, onRetry: model.retryMembers, onOpenProfile: onOpenProfile)
        }
    }

    /// 返回：删除状态时退出删除，看着结果时回到打字，打字时关掉搜索
    private func back() {
        if model.editingHistory {
            model.editingHistory = false
        } else if model.shown != nil {
            model.backToTyping()
            focused = true
        } else {
            focused = false
            onClose()
        }
    }
}

extension SearchScope {
    /// 在框左边和搜索历史里的叫法，和网页搜索框一样：全部、分区名、用户；分区不认识时叫"帖子"
    func label(_ categories: [SeekXCore.Category]) -> String {
        switch self {
        case .users: "用户"
        case .posts(nil): "全部"
        case .posts(let key?): categories.first { $0.key == key }?.name ?? "帖子"
        }
    }
}

/// 框左边的种类按钮和后面的竖线：点开菜单先选帖子或用户，帖子后面有箭头，点进去换成分区那一级（searchable 里的分区）
private struct ScopeSwitch: View {
    let scope: SearchScope
    let categories: [SeekXCore.Category]
    let searchable: [SeekXCore.Category]
    let onChoose: (SearchScope) -> Void
    @State private var open = false
    @State private var inPosts = false

    var body: some View {
        HStack(spacing: 0) {
            Button {
                inPosts = false
                open = true
            } label: {
                HStack(spacing: 0) {
                    Text(scope.label(categories))
                        .textStyle(.bodyLarge)
                        .foregroundStyle(Theme.onSurface)
                        .lineLimit(1)
                    Image(icon: .dropDown).foregroundStyle(Theme.onSurfaceVariant)
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plainFade)
            .accessibilityLabel("搜什么：\(scope.label(categories))")
            .popupMenu(isPresented: $open) {
                if inPosts {
                    PopupMenuBack("帖子") { inPosts = false }
                    PopupMenuItem("全部", checked: scope == .posts(category: nil)) { onChoose(.posts(category: nil)) }
                    ForEach(searchable, id: \.key) { category in
                        PopupMenuItem(category.name, checked: scope == .posts(category: category.key)) { onChoose(.posts(category: category.key)) }
                    }
                } else {
                    PopupMenuItem("帖子", checked: scope != .users, opensLevel: true) { inPosts = true }
                    PopupMenuItem("用户", checked: scope == .users) { onChoose(.users) }
                }
            }
            Rectangle()
                .fill(Theme.outlineVariant)
                .frame(width: 1, height: 18)
                .padding(.leading, 6)
        }
    }
}

/// 搜索历史，没有时整块不显示：标题右边平时是细线垃圾桶，点了进入删除状态，每条带 ×、点条目不搜，标题右边换成"全部删除 | 完成"，
/// 全部删除先问一句；删光了自己退出删除状态
private struct SearchHistoryPanel: View {
    let entries: [SearchEntry]
    let categories: [SeekXCore.Category]
    @Binding var editing: Bool
    let onPick: (SearchEntry) -> Void
    let onRemove: (SearchEntry) -> Void
    let onClear: () -> Void
    @State private var confirming = false

    var body: some View {
        ScrollView {
            if !entries.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        ForEach(entries, id: \.self) { entry in
                            HistoryChip(entry: entry, label: entry.scope.label(categories), editing: editing) {
                                onPick(entry)
                            } onRemove: {
                                onRemove(entry)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .onChange(of: entries.isEmpty) { empty in
            if empty { editing = false }
        }
        .modal(isPresented: $confirming) {
            AlertDialog(title: "删除全部搜索历史？", actions: [DialogAction("取消"), DialogAction("删除", destructive: true, action: onClear)])
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text("搜索历史")
                .textStyle(.bodyMedium)
                .foregroundStyle(Theme.onSurfaceVariant)
                .frame(maxWidth: .infinity, alignment: .leading)
            if editing {
                HStack(spacing: 0) {
                    headerAction("全部删除") { confirming = true }
                    Rectangle().fill(Theme.outlineVariant).frame(width: 1, height: 14)
                    headerAction("完成") { editing = false }
                }
                .offset(x: 6)
            } else {
                PlainIconButton("删除搜索历史") { editing = true } content: {
                    Image(decorative: "trashLine", bundle: .module).resizable().scaledToFit().frame(width: trashIcon, height: trashIcon)
                        .foregroundStyle(Theme.outline)
                }
                .offset(x: trashOverhang)
            }
        }
        .frame(minHeight: 44)
    }

    /// 删除状态时标题右边的一个字按钮
    private func headerAction(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .textStyle(.bodyMedium)
                .foregroundStyle(Theme.onSurfaceVariant)
                .padding(.horizontal, 6)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plainFade)
    }
}

/// 搜索历史里的一条：搜的词，后面小字是当时搜的种类；删除状态时最后一个 ×，点 × 删掉，点别处不搜
private struct HistoryChip: View {
    let entry: SearchEntry
    let label: String
    let editing: Bool
    let onPick: () -> Void
    let onRemove: () -> Void

    var body: some View {
        if editing {
            chip
        } else {
            Button(action: onPick) { chip }
                .buttonStyle(.fade)
        }
    }

    private var chip: some View {
        HStack(spacing: 0) {
            Text(entry.query)
                .textStyle(.bodyMedium)
                .foregroundStyle(Theme.onSurface)
                .lineLimit(1)
            Text(label)
                .textStyle(.labelSmall)
                .foregroundStyle(Theme.onSurfaceVariant)
                .lineLimit(1)
                .fixedSize()
                .padding(.leading, 6)
            if editing {
                Button(action: onRemove) {
                    Image(icon: .close)
                        .sized(16)
                        .foregroundStyle(Theme.onSurfaceVariant)
                        .frame(width: 30, height: 30)
                        .contentShape(Circle())
                }
                .buttonStyle(.plainFade)
                .accessibilityLabel("删除")
            }
        }
        .padding(.leading, 13)
        .padding(.trailing, editing ? 2 : 13)
        .frame(minHeight: historyChipHeight)
        .background(Theme.fill, in: Capsule())
    }
}
