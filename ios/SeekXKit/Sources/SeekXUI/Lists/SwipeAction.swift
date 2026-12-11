import SwiftUI

private let actionIcon: CGFloat = 22
private let stackedGap: CGFloat = 4
private let sideGap: CGFloat = 6

/// 点内容合上、点操作滑出去、别的项露出操作时合上都用它：不回弹，约 0.3 秒，开头快结尾慢慢停住
private let slide = Animation.spring(response: 0.3, dampingFraction: 1)

/// 拉过执行线时，操作的图标和字从原位跳到贴着内容边缘，退回线内时跳回去
private let pin = Animation.spring(response: 0.2, dampingFraction: 1)

/// 一个列表里的左滑：同一时间只有一项露着操作，开始拖另一项时前一项合上；列表滚动、从头重新取时由列表调 `close()`
@MainActor
public final class SwipeGroup: ObservableObject {
    /// 露着操作或正被拖着的那一项
    @Published fileprivate var open: AnyHashable?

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
        modifier(ClosesSwipe(group: group, owner: owner))
    }
}

private struct ClosesSwipe: ViewModifier {
    @ObservedObject var group: SwipeGroup
    let owner: AnyHashable?

    func body(content: Content) -> some View {
        content.overlay {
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
/// 拖动由 `DragTracker` 认：横着拖归这里，竖着滑归列表，开始拖了内容就不算点；往右拉过合上的位置越拉越拉不动。
/// 松手时按速度算出会滑到哪，和系统的左滑一样：过了执行线就整个滑出去，过了操作宽度的一半就露出操作，否则合上；拖着时内容整个拉出去也执行
public struct SwipeAction<ID: Hashable, S: Shape, Content: View>: View {
    private let id: ID
    @ObservedObject private var group: SwipeGroup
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

    /// 内容往左移开了多少：0 是合上，width 是露出操作，整行宽是滑出去了；往右拉过头时是负的
    @State private var offset: CGFloat = 0
    /// 正拖着时，开始拖那一刻内容移开了多少；没在拖时为 nil
    @State private var dragStart: CGFloat?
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
        Button(action: tapContent) { content }
            .buttonStyle(.highlight)
            // 读屏聚焦的是这个按钮，操作挂在它上面：读屏用户在操作菜单里选，不用左滑
            .accessibilityActions {
                if enabled { Button(label, action: onAction) }
            }
            .offset(x: -offset)
            .background(alignment: .leading) { actionLayer }
            .background {
                DragTracker(axis: .horizontal, enabled: enabled, onBegan: began, onChanged: dragged, onEnded: released)
            }
            .clipShape(shape)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { rowWidth = $0 }
            .closesSwipe(in: group, except: AnyHashable(id))
            .onReach(rowWidth, of: offset, perform: execute)
            .onChange(of: group.open) { open in
                if open != AnyHashable(id), offset > 0 { withAnimation(slide) { offset = 0 } }
            }
    }

    /// 拉过了执行线：这时停住松手就执行
    private var beyond: Bool { rowWidth > 0 && offset >= rowWidth * swipeCommitFraction }

    private func began() {
        dragStart = offset
        done = false
        group.open = AnyHashable(id)
    }

    /// 手指从开始拖的地方横着走了 moved（往右是正）：内容跟着走，往右拉过合上的位置时有阻力，往左最多整个出去；拉过执行线或退回线内时震一下
    private func dragged(_ moved: CGFloat) {
        guard let start = dragStart, rowWidth > 0 else { return }
        let shift = start - moved
        let wasBeyond = beyond
        offset = shift < 0 ? DragSettle.resisted(shift, dimension: rowWidth) : min(shift, rowWidth)
        if beyond != wasBeyond { Haptic.threshold.play() }
    }

    /// 松手时手指的横向速度是 velocity（往右是正）
    private func released(_ velocity: CGFloat) {
        guard dragStart != nil, rowWidth > 0 else { return }
        dragStart = nil
        let speed = -velocity
        let landing = DragSettle.projected(offset, velocity: speed)
        let target: CGFloat = landing >= rowWidth * swipeCommitFraction ? rowWidth : landing >= width / 2 ? width : 0
        withAnimation(DragSettle.spring(from: offset, to: target, velocity: speed)) { offset = target }
        if target == 0 { leaveGroup() }
    }

    /// 内容整个出去了：执行一次，再立刻回到合上。执行后这一项通常被列表去掉，看不到回来这一步；撤销后放回来时是合上的
    private func execute() {
        guard !done else { return }
        done = true
        dragStart = nil
        onAction()
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) { offset = 0 }
        leaveGroup()
    }

    private func tapContent() {
        if offset > 0 {
            withAnimation(slide) { offset = 0 }
            leaveGroup()
        } else {
            onClick()
        }
    }

    /// 点了操作：内容从露出操作的地方接着往左滑出去，出去了执行
    private func slideAway() {
        done = false
        withAnimation(slide) { offset = rowWidth }
    }

    /// 合上了，不再是 group 里露着的那一项
    private func leaveGroup() {
        if group.open == AnyHashable(id) { group.open = nil }
    }

    /// 内容后面露出来的操作：底色铺在露出来的那一段，点它执行；图标和字平时停在最右边 width 宽的地方，拉过执行线时贴着内容的边走
    private var actionLayer: some View {
        let shown = min(max(offset, 0), rowWidth)
        return ZStack(alignment: .leading) {
            Rectangle()
                .fill(color)
                .frame(width: shown)
                .contentShape(Rectangle())
                .onTapGesture(perform: slideAway)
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
            .allowsHitTesting(false)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var actionParts: some View {
        icon?.sized(actionIcon)
        Text(label).textStyle(.labelLarge).lineLimit(1)
    }
}
