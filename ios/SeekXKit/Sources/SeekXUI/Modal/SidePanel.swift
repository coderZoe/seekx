import SwiftUI

private let sideRadius: CGFloat = 22

/// 从左边滑出、贴着左边的面板，宽 width，放不下时上下滚动；点遮罩、往左拖都能收起。放在 `.modal` 里，里面要关时调 `ModalPresentation.dismiss`。
/// 往左拖由 `DragTracker` 认，在面板上拖：横拖归这里，竖拖归面板里的上下滚动，开始拖了手指下的那一行就不算点；往右拉过头越拉越拉不动。
/// 松手时按速度算出会滑到哪：过了面板宽的一半就滑出去收起，否则弹回去。面板里的内容放得下时竖着也跟手回弹，和系统的列表一样，竖着拖也不算点
public struct SidePanel<Content: View>: View {
    private let width: CGFloat
    private let content: Content
    @EnvironmentObject private var modal: ModalPresentation
    /// 面板往左移开了多远：0 是全露出来，width 是全出去了，往右拉过头时是负的
    @State private var shift: CGFloat = 0
    /// 正拖着时，开始拖那一刻面板移开了多少；没在拖时为 nil
    @State private var dragStart: CGFloat?

    public init(width: CGFloat, @ViewBuilder content: () -> Content) {
        self.width = width
        self.content = content()
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            if modal.isShown {
                Rectangle()
                    .fill(Theme.panelScrim)
                    .opacity(shown)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { modal.dismiss() }
                    .accessibilityHidden(true)
                    .transition(.opacity)
                    .zIndex(0)
                panel
                    .offset(x: -shift)
                    .background {
                        DragTracker(axis: .horizontal, onBegan: began, onChanged: dragged, onEnded: released)
                    }
                    .transition(.move(edge: .leading))
                    .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .onReach(width, of: shift) { modal.dismiss() }
    }

    /// 面板露出来几成，遮罩跟着变淡
    private var shown: CGFloat {
        min(max(1 - shift / width, 0), 1)
    }

    private var panel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(12)
        }
        .frame(width: width)
        .background {
            // 底色铺到屏幕的上下边和左边，状态栏、底部横条那一截也是面板
            UnevenRoundedRectangle(bottomTrailingRadius: sideRadius, topTrailingRadius: sideRadius)
                .fill(Theme.drawerSurface)
                .ignoresSafeArea(edges: [.vertical, .leading])
        }
    }

    private func began() {
        dragStart = shift
    }

    /// 手指从开始拖的地方横着走了 moved（往右是正）：面板跟着走，往右拉过全露出来的位置时有阻力，往左最多整块出去
    private func dragged(_ moved: CGFloat) {
        guard let start = dragStart else { return }
        let position = start - moved
        shift = position < 0 ? DragSettle.resisted(position, dimension: width) : min(position, width)
    }

    /// 松手时手指的横向速度是 velocity（往右是正）
    private func released(_ velocity: CGFloat) {
        guard dragStart != nil else { return }
        dragStart = nil
        let speed = -velocity
        let target = DragSettle.projected(shift, velocity: speed) > width / 2 ? width : 0
        withAnimation(DragSettle.spring(from: shift, to: target, velocity: speed)) { shift = target }
    }
}
