import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let pinnedRadius: CGFloat = 12
private let dotSize: CGFloat = 5
private let dotGap: CGFloat = 5

/// 轮播首尾相接：页数取得很大，从中间开始，第 n 页显示第 n % 帖子数 个
private let loopPages = 100_000

/// 自动换下一个时滑过去的样子
private let rotateMotion = Animation.timingCurve(0.4, 0, 0.2, 1, duration: 0.32)

extension View {
    /// 置顶细条、轮播在列表里的边距
    func pinnedMargin() -> some View {
        padding(.horizontal, 12).padding(.vertical, 3)
    }
}

/// 一条置顶帖的细长条，点一下打开。置顶帖不能左滑屏蔽，不想看置顶用设置里的开关
struct PinnedStrip: View {
    let post: PostSummary
    let seen: Bool
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) { PinnedContent(post: post, seen: seen, bottom: 10) }
            .buttonStyle(.highlight)
            .pinnedCard()
    }
}

/// 首页、分区第一页最上面的轮播置顶：和置顶细条一样的一条，下面一排小圆点；左右滑换一个、首尾相接，
/// 停下来满 `rotateInterval` 自动换下一个，拖着、滑着、不在屏幕上或 app 不在前台时不换；只有一个时是普通的置顶细条
struct RotatingPinned: View {
    let posts: [PostSummary]
    let marked: Records<Int, Visit>
    let onOpenPost: (PostSummary) -> Void

    var body: some View {
        if posts.count == 1, let post = posts.first {
            PinnedStrip(post: post, seen: marked.contains(post.id)) { onOpenPost(post) }
        } else {
            Carousel(posts: posts, marked: marked, onOpenPost: onOpenPost)
                .id(posts.count)
        }
    }
}

private struct Carousel: View {
    let posts: [PostSummary]
    let marked: Records<Int, Visit>
    let onOpenPost: (PostSummary) -> Void
    @State private var page: Int?
    @State private var onScreen = false
    /// 横着滚到了哪：拖着、滑着、自动换的时候一直在变，停下来才不变
    @State private var offset: CGFloat = 0
    @Environment(\.scenePhase) private var scenePhase

    init(posts: [PostSummary], marked: Records<Int, Visit>, onOpenPost: @escaping (PostSummary) -> Void) {
        self.posts = posts
        self.marked = marked
        self.onOpenPost = onOpenPost
        _page = State(initialValue: loopPages / 2 - loopPages / 2 % posts.count)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(0..<loopPages, id: \.self) { index in
                        let post = posts[index % posts.count]
                        Button { onOpenPost(post) } label: { PinnedContent(post: post, seen: marked.contains(post.id), bottom: 7) }
                            .buttonStyle(.highlight)
                            .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
                .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .scrollView).minX }) { offset = $0 }
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .scrollPosition(id: $page)
            Dots(count: posts.count, current: (page ?? 0) % posts.count)
                .padding(.bottom, 7)
        }
        .pinnedCard()
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        // 位置一变就重新计时：从停下来那一刻起等满一个间隔再换，换的过程中位置在变，换完又从头计时
        .task(id: RotationClock(offset: offset, running: onScreen && scenePhase == .active)) {
            guard onScreen, scenePhase == .active else { return }
            do {
                try await Task.sleep(for: rotateInterval)
            } catch {
                return
            }
            withAnimation(rotateMotion) { page = (page ?? 0) + 1 }
        }
    }
}

/// 轮播的计时从哪一刻算起：横着滚到的位置，和现在该不该自己换（在屏幕上、app 在前台）
private struct RotationClock: Hashable {
    let offset: CGFloat
    let running: Bool
}

/// 置顶细条里的一行：置顶标签、标题、回复数。精品、只读、等级不放在标题旁边，点进帖子里看
private struct PinnedContent: View {
    let post: PostSummary
    let seen: Bool
    let bottom: CGFloat

    var body: some View {
        HStack(spacing: 8) {
            Tag("置顶")
            Text(post.title)
                .textStyle(.bodyMedium)
                .foregroundStyle(seen ? Theme.visitedTitle : Theme.onSurface)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            MetaCount.comments(post.comments)
        }
        .padding(EdgeInsets(top: 10, leading: 12, bottom: bottom, trailing: 12))
        .background(Theme.surfaceContainerLow)
        .contentShape(Rectangle())
    }
}

/// 一排小圆点，一个点一个帖子，正显示的那个是主色
private struct Dots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: dotGap) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index == current ? Theme.primary : Theme.outlineVariant)
                    .frame(width: dotSize, height: dotSize)
            }
        }
        .animation(.default, value: current)
        .accessibilityHidden(true)
    }
}

extension View {
    /// 置顶的外框：圆角的浅灰底，和帖子卡片同一种底色
    fileprivate func pinnedCard() -> some View {
        background(Theme.surfaceContainerLow)
            .clipShape(RoundedRectangle(cornerRadius: pinnedRadius))
    }
}
