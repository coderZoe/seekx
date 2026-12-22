import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let cardRadius: CGFloat = 14
private let cardAvatar: CGFloat = 22

/// 左滑露出的"屏蔽"有多宽，宽一些按钮离屏幕右边远，好点
private let blockWidth: CGFloat = 124
private let authorGap: CGFloat = 6

/// 占位卡片标题第二行的长度
private let titleTail: CGFloat = 0.56

/// 第一次加载时画的占位卡片数，屏幕外的不会画出来
private let boneCards = 10

/// 列表最上面的锚点，回到顶部时滚到这里
let listTop = "top"

/// 连续滑动的帖子列表：最上面是轮播置顶，下面是按 filter 显示的帖子，看过的（marked）标题淡一些，普通帖子能左滑屏蔽；
/// refreshable 为 true 时能下拉刷新，滑到快底时接着取；highlight 是搜索的词，标题里的这些词用主题色标出来
struct PostList: View {
    @ObservedObject var posts: PagedList<PostSummary, Int>
    let rotating: [PostSummary]
    @ObservedObject var filter: PostFilter
    let marked: Records<Int, Visit>
    /// 不为 nil 时能下拉刷新，没取到时在这里提示
    var toasts: ToastState?
    var highlight: String?
    /// 再点底部栏这一格时变：先回到顶部，再刷新
    var reselected = 0
    @Binding var scrolled: Bool
    let onOpenPost: (PostSummary) -> Void
    let onBlock: (PostSummary) -> Void
    @State private var swipes = SwipeGroup()

    /// 下拉刷新做什么，不能下拉刷新时为 nil
    private var refresh: (() async -> Void)? {
        guard let toasts else { return nil }
        let posts = posts
        return { await posts.refresh(toasts: toasts) }
    }

    var body: some View {
        let shown = posts.items.filter(filter.shows)
        let shownRotating = rotating.filter(filter.showsRotating)
        let words = highlight.map(searchWords) ?? []
        if shown.isEmpty {
            PageStatus(posts: posts)
        } else {
            RefreshScroll(scrolled: $scrolled, refresh: refresh) { proxy in
                LazyVStack(spacing: 0) {
                    Color.clear.frame(height: 0).id(listTop)
                    if !shownRotating.isEmpty {
                        RotatingPinned(posts: shownRotating, marked: marked, onOpenPost: onOpenPost)
                            .closesSwipe(in: swipes)
                            .pinnedMargin()
                    }
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, post in
                        Group {
                            if post.pinned {
                                PinnedStrip(post: post, seen: marked.contains(post.id)) { onOpenPost(post) }
                                    .closesSwipe(in: swipes)
                                    .pinnedMargin()
                            } else {
                                SwipeAction(
                                    id: post.id,
                                    group: swipes,
                                    label: "屏蔽",
                                    icon: Image(icon: .block),
                                    color: Theme.destructiveTile,
                                    contentColor: Theme.destructive,
                                    width: blockWidth,
                                    shape: RoundedRectangle(cornerRadius: cardRadius),
                                    onAction: { onBlock(post) },
                                    onClick: { onOpenPost(post) }
                                ) {
                                    PostCard(post: post, seen: marked.contains(post.id), words: words)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 4)
                            }
                        }
                        .loadsMore(posts, at: index, of: shown.count)
                    }
                    PagingStatus(posts).padding(20)
                }
                // 列表一滚动、从头重新取，露着的"屏蔽"就合上
                .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .refreshScroll).minY }) { _ in swipes.close() }
                .onChange(of: posts.refreshing) { refreshing in
                    if refreshing { swipes.close() }
                }
                .padding(.vertical, 6)
                .onChange(of: reselected) { _ in
                    withAnimation { proxy.scrollTo(listTop, anchor: .top) }
                    Task { await refresh?() }
                }
            }
        }
    }
}

/// 帖子卡片：上面是标题，看过的（seen）淡一些，words 里的词用主题色标出来；下面一行左边是头像、作者、分区、时间，右边是计数
private struct PostCard: View {
    let post: PostSummary
    let seen: Bool
    let words: [String]

    var body: some View {
        CardLayout {
            Text(marked(post.title, words: words))
                .textStyle(.titleMedium)
                .foregroundStyle(seen ? Theme.visitedTitle : Theme.onSurface)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        } author: {
            AuthorLine(post: post)
        } counts: {
            MetaCount.views(post.views)
            MetaCount.comments(post.comments)
        }
    }
}

/// 帖子卡片的排版：标题在上，下面一行左边是作者那一组，右边是计数。真卡片和占位卡片共用
private struct CardLayout<Title: View, Author: View, Counts: View>: View {
    @ViewBuilder let title: Title
    @ViewBuilder let author: Author
    @ViewBuilder let counts: Counts

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            title
            HStack(spacing: 10) {
                HStack(spacing: 6) { author }.frame(maxWidth: .infinity, alignment: .leading)
                counts
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .foregroundStyle(Theme.onSurface)
        .background(Theme.surfaceContainerLow)
        .contentShape(Rectangle())
    }
}

/// 卡片下面一行左边：头像、作者、分区、标记、时间，放不下时先去掉只读、再去掉精品、再去掉阅读等级，还放不下才把作者名截短
private struct AuthorLine: View {
    let post: PostSummary

    var body: some View {
        AuthorLayout(gap: authorGap) {
            Avatar(uid: post.authorUid, size: cardAvatar).layoutValue(key: AuthorPart.self, value: .avatar)
            Text(nameOrUid(post.authorName, post.authorUid))
                .textStyle(.labelMedium)
                .lineLimit(1)
                .layoutValue(key: AuthorPart.self, value: .name)
            if let category = post.categoryName {
                Tag(category).layoutValue(key: AuthorPart.self, value: .category)
            }
            if post.award { AwardTag().layoutValue(key: AuthorPart.self, value: .award) }
            if post.locked { ReadOnlyTag().layoutValue(key: AuthorPart.self, value: .readOnly) }
            if let readLimit = post.readLimit { ReadLimitTag(readLimit).layoutValue(key: AuthorPart.self, value: .readLimit) }
            MetaText(relativeTime(post.lastActive)).layoutValue(key: AuthorPart.self, value: .time)
        }
        .clipped()
    }
}

/// 卡片下面一行左边的几样，排的先后就是这里的顺序
nonisolated private enum AuthorPart: Int, LayoutValueKey, Comparable {
    case avatar, name, category, award, readOnly, readLimit, time

    static let defaultValue = AuthorPart.time

    /// 放不下时先去掉谁：只读、精品、阅读等级。普通帖子大多没有只读，精品其次，等级最常见、留到最后
    static let dropOrder: [AuthorPart] = [.readOnly, .award, .readLimit]

    static func < (a: AuthorPart, b: AuthorPart) -> Bool { a.rawValue < b.rawValue }
}

/// 一行排开，放不下时按 `AuthorPart.dropOrder` 去掉标记，还放不下才把名字截短；去掉的不占位置，放到这一行右边外面、被裁掉
private struct AuthorLayout: Layout {
    let gap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.reduce(0) { $0 + $1.sizeThatFits(.unspecified).width + gap }
        return CGSize(width: width, height: subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let parts = subviews.map { ($0[AuthorPart.self], $0) }
        let name = parts.first { $0.0 == .name }?.1
        let nameWidth = name?.sizeThatFits(.unspecified).width ?? 0
        var shown = Set(parts.map(\.0)).subtracting([.name])
        let fixedWidth = { (part: AuthorPart) in parts.first { $0.0 == part }?.1.sizeThatFits(.unspecified).width ?? 0 }
        func width(_ name: CGFloat) -> CGFloat { name + shown.reduce(0) { $0 + fixedWidth($1) } + gap * CGFloat(shown.count) }
        for part in AuthorPart.dropOrder where width(nameWidth) > bounds.width {
            shown.remove(part)
        }
        let nameRoom = max(bounds.width - width(0), 0)
        var x = bounds.minX
        for (part, view) in parts.sorted(by: { $0.0 < $1.0 }) {
            guard part == .name || shown.contains(part) else {
                view.place(at: CGPoint(x: bounds.maxX + gap, y: bounds.midY), anchor: .leading, proposal: .unspecified)
                continue
            }
            let size = part == .name ? CGSize(width: min(nameWidth, nameRoom), height: view.sizeThatFits(.unspecified).height) : view.sizeThatFits(.unspecified)
            view.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(size))
            x += size.width + gap
        }
    }
}

/// 帖子卡片的占位，和真卡片用同一个排版，换成真卡片时位置不变；标题第二行宽 tailWidth
private struct PostCardBone: View {
    let tailWidth: CGFloat

    var body: some View {
        CardLayout {
            VStack(alignment: .leading, spacing: 0) {
                TextBone(.titleMedium)
                TextBone(.titleMedium).frame(width: tailWidth)
            }
        } author: {
            AvatarBone(size: cardAvatar)
            TextBone(.labelMedium).frame(width: 56)
            TagBone(width: 30)
            TextBone(.bodySmall).frame(width: 44)
        } counts: {
            TextBone(.bodySmall).frame(width: 36)
            TextBone(.bodySmall).frame(width: 28)
        }
        .clipShape(RoundedRectangle(cornerRadius: cardRadius))
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }
}

/// 还没有能显示的帖子时占满页面的状态：出错时写原因；没有下一页了写"没有帖子"；其余时候画占位，接着取下一页
private struct PageStatus: View {
    @ObservedObject var posts: PagedList<PostSummary, Int>

    var body: some View {
        if let error = posts.error {
            StatusView(icon: Image(icon: .warning), title: error, action: posts.ended ? nil : StatusAction("重试", action: posts.loadMore))
        } else if posts.ended, !posts.loading {
            StatusView(icon: Image(icon: .post), title: "没有帖子")
        } else {
            // 占位卡片比屏幕高：铺在一块和页面一样大的底上，多出来的裁掉，不把页面撑高
            GeometryReader { page in
                Skeleton {
                    VStack(spacing: 0) {
                        ForEach(0..<boneCards, id: \.self) { _ in PostCardBone(tailWidth: page.size.width * titleTail) }
                    }
                    .padding(.vertical, 6)
                    .foregroundStyle(Theme.onSurface)
                }
            }
            .clipped()
            .loadsMoreWhenShown(posts)
        }
    }
}

/// 左滑屏蔽一个帖子：记进屏蔽的帖子，列表里就不再显示，提示一声、能撤销。首页、推荐阅读和搜索结果都用它
func blockPost(_ post: PostSummary, in blockedPosts: BlockedPosts, toasts: ToastState) {
    blockedPosts.block(post)
    toasts.show(.done("已屏蔽这个帖子") { blockedPosts.unblock(post.id) })
}

extension View {
    /// 按屏蔽名单过滤帖子的页面：页面出现、回到前台时，屏蔽名单上次没取到的再取一次
    func retriesBlockList(_ blocks: Blocks) -> some View {
        modifier(BlockListRetry(blocks: blocks))
    }
}

private struct BlockListRetry: ViewModifier {
    let blocks: Blocks
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.task(id: scenePhase) {
            if scenePhase == .active { blocks.retryIfFailed() }
        }
    }
}

/// 搜索框里的字按空格（半角、全角）分成的几个词
private func searchWords(_ query: String) -> [String] {
    query.split(whereSeparator: { $0 == " " || $0 == "\u{3000}" }).map(String.init)
}

/// text 里出现 words 中任何一个词（不分大小写）的地方用主题色
private func marked(_ text: String, words: [String]) -> AttributedString {
    var result = AttributedString(text)
    for word in words {
        var from = text.startIndex
        while let found = text.range(of: word, options: .caseInsensitive, range: from..<text.endIndex) {
            if let range = Range(found, in: result) { result[range].foregroundColor = Theme.primary.color }
            from = found.upperBound
        }
    }
    return result
}
