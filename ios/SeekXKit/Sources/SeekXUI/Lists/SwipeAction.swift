import SwiftUI

private let actionIcon: CGFloat = 22
private let stackedGap: CGFloat = 4
private let sideGap: CGFloat = 6

/// 点内容合上、点操作滑出去、别的项露出操作时合上都用它：不回弹，约 0.3 秒，开头快结尾慢慢停住
private let slide = Animation.spring(duration: 0.3, bounce: 0)

/// 拉过执行线时，操作的图标和字从原位跳到贴着内容边缘，退回线内时跳回去
private let pin = Animation.spring(duration: 0.2, bounce: 0)

/// 一个列表里的左滑：同一时间只有一项露着操作，开始拖另一项时前一项合上；列表滚动、从头重新取时由列表调 `close()`
@MainActor @Observable
public final class SwipeGroup {
    /// 露着操作或正被拖着的那一项
    fileprivate var open: AnyHashable?

    public init() {}

    /// 合上露着的那一项
    public func close() {
        if open != nil { open = nil }
    }
}

extension View {
    /// 列表里不能左滑的项（置顶、轮播）：group 里有一项露着操作时，点这一项只是把那一项合上
    public func closesSwipe(in group: SwipeGroup) -> some View {
        closesSwipe(in: group, except: nil)
    }

    /// group 里露着操作的不是 owner 时，点这里只是把它合上
    fileprivate func closesSwipe(in group: SwipeGroup, except owner: AnyHashable?) -> some View {
        overlay {
            if let open = group.open, open != owner {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { group.close() }
                    .accessibilityHidden(true)
            }
        }
    }
}

/// 左滑露出一个操作的一块：停在露出 width 宽的操作处，点操作或拉过整行一半松手就执行，执行时先整个滑出去再调 onAction；
/// 点内容时露着操作就合上，否则调 onClick。content 自己画底色，整块裁成 shape；id 在 group 里认出这一项；enabled 为 false 时（多选这类时候）不能左滑，点内容照样调 onClick。
/// 左滑用系统的横向滚动来做：内容后面接着一段和整行一样宽的空白，往左滚就是往左拖，最远滚到内容整个出去；横拖还是竖着滑由系统分辨，开始拖了内容就不算点。
/// 停靠规则（`SwipeSnap`）连代码发起的滚动也会经过：滚回合上的目标它不改；点操作时不靠滚动，而是让内容从露出操作的地方再往左平移出去
public struct SwipeAction<ID: Hashable, S: Shape, Content: View>: View {
    private let id: ID
    private let group: SwipeGroup
    private let label: String
    private let icon: Image?
    private let color: ThemeColor
    private let contentColor: ThemeColor
    private let width: CGFloat
    private let shape: S
    private let enabled: Bool
    private let onAction: () -> Void
    private let onClick: () -> Void
    private let content: Content

    /// 内容往左滚开了多少：0 是合上，width 是露出操作，整行宽是滑出去了
    @State private var offset: CGFloat = 0
    /// 点了操作后内容在滚开的位置上再往左平移出去多少
    @State private var leaving: CGFloat = 0
    @State private var rowWidth: CGFloat = 0
    /// 这一次滑出去已经执行过了
    @State private var done = false

    public init(
        id: ID,
        group: SwipeGroup,
        label: String,
        icon: Image? = nil,
        color: ThemeColor,
        contentColor: ThemeColor,
        width: CGFloat,
        shape: S,
        enabled: Bool = true,
        onAction: @escaping () -> Void,
        onClick: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.id = id
        self.group = group
        self.label = label
        self.icon = icon
        self.color = color
        self.contentColor = contentColor
        self.width = width
        self.shape = shape
        self.enabled = enabled
        self.onAction = onAction
        self.onClick = onClick
        self.content = content()
    }

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    Button { tapContent(proxy) } label: { content }
                        .buttonStyle(.highlight)
                        // 读屏聚焦的是这个按钮，操作挂在它上面：读屏用户在操作菜单里选，不用左滑
                        .accessibilityActions {
                            if enabled { Button(label, action: onAction) }
                        }
                        .containerRelativeFrame(.horizontal)
                        // 只平移内容这一块：量滚动位置的那一层不跟着动，滚开多少还是滚开多少
                        .offset(x: -leaving)
                        .id(Spot.content)
                    // 露出来的操作那一段：点了执行
                    Color.clear
                        .frame(width: width)
                        .contentShape(Rectangle())
                        .onTapGesture { slideAway(proxy) }
                        .accessibilityHidden(true)
                    // 再往后是滑出去时让内容整个离开的空白，加上操作那一段正好一整行宽
                    Color.clear
                        .frame(width: max(rowWidth - width, 0))
                        .accessibilityHidden(true)
                }
                .onGeometryChange(for: CGFloat.self, of: { -$0.frame(in: .scrollView).minX }) { offset = $0 }
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(!enabled)
            .scrollTargetBehavior(SwipeSnap(reveal: width))
            .background(alignment: .leading) { actionLayer }
            .clipShape(shape)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { rowWidth = $0 }
            .closesSwipe(in: group, except: AnyHashable(id))
            .sensoryFeedback(Haptic.threshold, trigger: beyond)
            .onChange(of: offset) { _, now in moved(now, proxy) }
            .onChange(of: group.open) { _, open in
                if open != AnyHashable(id), offset > 0 { withAnimation(slide) { proxy.scrollTo(Spot.content, anchor: .leading) } }
            }
        }
    }

    /// 内容现在一共往左移开了多少
    private var shift: CGFloat { offset + leaving }

    /// 拉过了执行线：这时停住松手就执行
    private var beyond: Bool { rowWidth > 0 && shift >= rowWidth * swipeCommitFraction }

    /// 内容滚到了 now：拖开了就成为 group 里露着的那一项，回到原处就不再是；整个滚出去了就执行
    private func moved(_ now: CGFloat, _ proxy: ScrollViewProxy) {
        let key = AnyHashable(id)
        if now > 0, group.open != key {
            group.open = key
        } else if now <= 0, group.open == key {
            group.open = nil
        }
        if rowWidth > 0, now >= rowWidth - 0.5 {
            execute(proxy)
        } else if now < rowWidth * swipeCommitFraction {
            done = false
        }
    }

    /// 内容整个出去了：执行一次，再立刻回到合上。执行后这一项通常被列表去掉，看不到回来这一步；撤销后放回来时是合上的
    private func execute(_ proxy: ScrollViewProxy) {
        guard !done else { return }
        done = true
        onAction()
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            leaving = 0
            proxy.scrollTo(Spot.content, anchor: .leading)
        }
    }

    private func tapContent(_ proxy: ScrollViewProxy) {
        if offset > 0 {
            withAnimation(slide) { proxy.scrollTo(Spot.content, anchor: .leading) }
        } else {
            onClick()
        }
    }

    /// 点了操作：内容从现在的位置再往左平移出去，出去了执行
    private func slideAway(_ proxy: ScrollViewProxy) {
        withAnimation(slide, completionCriteria: .logicallyComplete) {
            leaving = max(rowWidth - offset, 0)
        } completion: {
            execute(proxy)
        }
    }

    /// 内容后面露出来的操作：底色铺在露出来的那一段；图标和字平时停在最右边 width 宽的地方，拉过执行线时贴着内容的边走
    private var actionLayer: some View {
        let shown = min(max(shift, 0), rowWidth)
        return ZStack(alignment: .leading) {
            Rectangle()
                .fill(color)
                .frame(width: shown)
                .frame(maxWidth: .infinity, alignment: .trailing)
            ViewThatFits(in: .vertical) {
                VStack(spacing: stackedGap) { actionParts }
                HStack(spacing: sideGap) { actionParts }
            }
            .foregroundStyle(contentColor)
            .frame(width: width)
            .frame(maxHeight: .infinity)
            .offset(x: beyond ? rowWidth - shown : rowWidth - width)
            .animation(pin, value: beyond)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var actionParts: some View {
        icon?.sized(actionIcon)
        Text(label).textStyle(.labelLarge).lineLimit(1)
    }
}

/// 左滑的一块里几处的位置
private enum Spot {
    /// 内容：滚到它的开头是合上
    static let content = "content"
}

/// 松手后停在哪，和系统的左滑一样按系统算出的会滑到哪里定：过了执行线就整个滑出去，过了操作宽度的一半就露出操作，否则合上。
/// 停住松手时就是松手的位置，甩得快时会滑得更远，甩过执行线也执行
private struct SwipeSnap: ScrollTargetBehavior {
    let reveal: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let row = context.containerSize.width
        guard row > 0 else { return }
        if target.rect.minX >= row * swipeCommitFraction {
            target.rect.origin.x = row
        } else if target.rect.minX >= reveal / 2 {
            target.rect.origin.x = reveal
        } else {
            target.rect.origin.x = 0
        }
    }
}
