import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let visitPadding: CGFloat = 16
private let deleteWidth: CGFloat = 84

/// 搜索时盖住列表的那层出现和收起时的渐变
private let coverFade = Animation.easeInOut(duration: 0.22)

/// 浏览历史：看过的帖子按日子分组，一天一张卡；点一条打开帖子，左滑删除，右上角进入多选，删完能撤销；右上角还能搜索看过的帖子。
/// 多选和搜索时左上角的返回是退出多选、收起搜索，这时不能从左边缘滑回上一页（藏起返回按钮，和系统一样）
public struct HistoryScreen: View {
    private let forum: Forum
    @ObservedObject private var history: History
    private let onBack: () -> Void
    private let onOpenPost: (_ postId: Int, _ title: String) -> Void
    @State private var toasts = ToastState()
    @State private var swipes = SwipeGroup()
    @State private var picking = false
    @State private var picked: Set<Int> = []
    @State private var searching = false
    @State private var query = ""
    @State private var scrolled = false
    @FocusState private var searchFocused: Bool

    public init(forum: Forum, onBack: @escaping () -> Void, onOpenPost: @escaping (_ postId: Int, _ title: String) -> Void) {
        self.forum = forum
        history = forum.history
        self.onBack = onBack
        self.onOpenPost = onOpenPost
    }

    public var body: some View {
        let visits = history.visits
        let pickedCount = picked.filter(visits.contains).count
        VStack(spacing: 0) {
            topBar(empty: visits.isEmpty)
            if visits.isEmpty {
                StatusView(icon: Image(decorative: "rowHistory", bundle: .module), title: "还没有看过的帖子")
            } else {
                ZStack(alignment: .top) {
                    VisitList(visits: visits, swipes: swipes, picking: picking, picked: picked, scrolled: $scrolled) { visit in
                        if picking { picked.toggle(visit.postId) } else { open(visit) }
                    } onDelete: { visit in
                        delete([visit.postId])
                    }
                    .accessibilityHidden(searching)
                    // 盖层和结果写明上下：ZStack 里正在退场的那一层不保证还在上面，不写时收起的渐变被列表挡住
                    if searching {
                        // 列表一直画到屏幕底边，盖住它的这层也铺到底边
                        Rectangle()
                            .fill(Theme.groupedBackground)
                            .ignoresSafeArea(edges: .bottom)
                            .contentShape(Rectangle())
                            .onTapGesture(perform: closeSearch)
                            .accessibilityHidden(true)
                            .transition(.opacity)
                            .zIndex(1)
                        let keyword = query.trimmingCharacters(in: .whitespaces)
                        if !keyword.isEmpty {
                            HistoryResults(results: visits.all.filter { $0.matches(keyword) }, query: keyword, onOpen: open)
                                .zIndex(2)
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if picking {
                PickBar(
                    all: pickedCount == visits.count,
                    deleteText: pickedCount > 0 ? "删除 \(pickedCount) 条" : "删除",
                    deletable: pickedCount > 0,
                    onToggleAll: { picked = pickedCount == visits.count ? [] : Set(visits.all.map(\.postId)) },
                    onDelete: {
                        delete(picked)
                        stopPicking()
                    }
                )
                .transition(.move(edge: .bottom))
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(toasts) }
        .navigationBarBackButtonHidden(picking || searching)
    }

    @ViewBuilder
    private func topBar(empty: Bool) -> some View {
        if searching {
            TopBar(centered: false, lined: scrolled, color: Theme.groupedBackground) {
                SearchField(query: $query, placeholder: "搜索看过的帖子", focused: $searchFocused, container: Theme.groupedCard)
                    .onAppear { searchFocused = true }
            } navigation: {
                BackButton(label: "收起搜索", action: closeSearch)
            }
        } else {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("浏览历史").textStyle(.titleLarge)
            } navigation: {
                BackButton { if picking { stopPicking() } else { onBack() } }
            } actions: {
                if picking {
                    PlainTextButton("完成", action: stopPicking)
                } else if !empty {
                    PlainIconButton("搜索", action: openSearch) { Image(icon: .search) }
                    PlainIconButton("删除记录", action: startPicking) { Image(icon: .delete) }
                }
            }
        }
    }

    private func open(_ visit: Visit) {
        onOpenPost(visit.postId, visit.title)
    }

    private func startPicking() {
        swipes.close()
        withAnimation(.rising) { picking = true }
    }

    private func stopPicking() {
        withAnimation(.rising) {
            picking = false
            picked = []
        }
    }

    private func openSearch() {
        swipes.close()
        withAnimation(coverFade) { searching = true }
    }

    private func closeSearch() {
        searchFocused = false
        withAnimation(coverFade) {
            searching = false
            query = ""
        }
    }

    /// 删除这些帖子的浏览记录，提示里能撤销
    private func delete(_ postIds: Set<Int>) {
        let removed = withAnimation { history.remove(postIds) }
        guard !removed.isEmpty else { return }
        let message = removed.count == 1 ? "已删除这条记录" : "已删除 \(removed.count) 条记录"
        toasts.show(.done(message) { withAnimation { history.restore(removed) } })
    }
}

/// 按天分组的浏览记录，一天一张卡；picking 时每行前面有选中用的圆圈，不能左滑。列表一滚动，露着的"删除"就合上
private struct VisitList: View {
    let visits: Records<Int, Visit>
    let swipes: SwipeGroup
    let picking: Bool
    let picked: Set<Int>
    @Binding var scrolled: Bool
    let onClick: (Visit) -> Void
    let onDelete: (Visit) -> Void

    var body: some View {
        let days = groupByDay(visits.all) { $0.viewedAt }
        RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
            LazyVStack(spacing: 0) {
                ForEach(days, id: \.date) { day in
                    GroupTitle(day.date.map { dayTitle($0) } ?? "")
                    ForEach(Array(day.items.enumerated()), id: \.element.postId) { index, visit in
                        HistoryRow(
                            visit: visit,
                            first: index == 0,
                            last: index == day.items.count - 1,
                            swipes: swipes,
                            picking: picking,
                            picked: picked.contains(visit.postId),
                            onClick: { onClick(visit) },
                            onDelete: { onDelete(visit) }
                        )
                    }
                }
                ListEnd("没有更多了").padding(.vertical, 18)
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .refreshScroll).minY }) { _ in swipes.close() }
            .padding(.bottom, 16)
        }
    }
}

/// 卡片里的一行：左滑露出删除，多选时前面是选中用的圆圈；first、last 是不是这一天的第一行、最后一行，决定圆角和顶上的细线
private struct HistoryRow: View {
    let visit: Visit
    let first: Bool
    let last: Bool
    let swipes: SwipeGroup
    let picking: Bool
    let picked: Bool
    let onClick: () -> Void
    let onDelete: () -> Void

    var body: some View {
        SwipeAction(
            id: visit.postId,
            group: swipes,
            label: "删除",
            color: Theme.destructiveTile,
            contentColor: Theme.destructive,
            width: deleteWidth,
            shape: groupRowShape(first: first, last: last),
            enabled: !picking,
            onAction: onDelete,
            onClick: onClick
        ) {
            HStack(spacing: 0) {
                if picking {
                    PickMark(picked: picked)
                        .padding(.leading, visitPadding)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
                VStack(spacing: 0) {
                    if !first {
                        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, visitPadding)
                    }
                    VisitRow(visit: visit)
                }
            }
            .background(Theme.groupedCard)
            .accessibilityAddTraits(picking && picked ? .isSelected : [])
        }
        .padding(.horizontal, groupCardMargin)
        .pageWidth()
    }
}

/// 一条浏览记录：time 不给时写几点看的，highlight 是标成主题色的字
private struct VisitRow: View {
    let visit: Visit
    var highlight = ""
    var time: String?

    var body: some View {
        PostBrief(
            title: visit.title,
            authorUid: visit.opUid,
            authorName: visit.opName,
            category: visit.category,
            readLimit: visit.readLimit,
            time: time ?? clockTime(visit.viewedAt),
            highlight: highlight
        )
        .padding(.horizontal, visitPadding)
        .padding(.vertical, 12)
    }
}

/// 搜索结果：顶栏下面一张卡，和浏览历史列表里的卡片一样，结果多时在卡片里滚动，每条写哪天几点看的；一条都没有时写"没有找到"
private struct HistoryResults: View {
    let results: [Visit]
    let query: String
    let onOpen: (Visit) -> Void

    var body: some View {
        GroupCard {
            if results.isEmpty {
                Text("没有找到")
                    .textStyle(.bodyMedium)
                    .foregroundStyle(Theme.fadedText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
            } else {
                FitScroll {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(results.enumerated()), id: \.element.postId) { index, visit in
                            Button { onOpen(visit) } label: {
                                VStack(spacing: 0) {
                                    if index > 0 {
                                        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, visitPadding)
                                    }
                                    VisitRow(visit: visit, highlight: query, time: "\(dayTitle(visit.viewedAt)) \(clockTime(visit.viewedAt))")
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.highlight)
                        }
                    }
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .padding(.vertical, 8)
    }
}
