import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let pinnedRadius: CGFloat = 12
private let dotSize: CGFloat = 5
private let dotGap: CGFloat = 5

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
    @StateObject private var state = PinnedCarouselState()
    @State private var onScreen = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 0) {
            // 翻页和置顶细条一样高：底下垫一条看不见的，翻页盖在它上面
            PinnedContent(post: posts[0], seen: false, bottom: 7)
                .hidden()
                .overlay { PinnedPager(posts: posts, marked: marked, state: state, onOpenPost: onOpenPost) }
            Dots(count: posts.count, current: state.current)
                .padding(.bottom, 7)
        }
        .pinnedCard()
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        // 停下来就从头计时，等满一个间隔换下一个；到点时手指按着就不换，再从头计时
        .task(id: RotationClock(round: state.round, running: onScreen && scenePhase == .active)) {
            guard onScreen, scenePhase == .active else { return }
            do {
                try await Task.sleep(for: rotateInterval)
            } catch {
                return
            }
            state.advance()
        }
    }
}

/// 轮播的计时从哪一刻算起：第几轮，和现在该不该自己换（在屏幕上、app 在前台）
private struct RotationClock: Hashable {
    let round: Int
    let running: Bool
}

/// 置顶细条里的一行：置顶标签、标题、回复数。精品、只读、等级不放在标题旁边，点进帖子里看
struct PinnedContent: View {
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
