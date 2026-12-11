import SwiftUI

/// 从底部升起、贴着底边的面板，放不下时面板里面上下滚动；点遮罩、往下拖都能收起，dismissible 为 false 时都不行，显示途中可以改（比如正在付款时不让关）。
/// 放在 `.modal` 里，里面要关时调 `ModalPresentation.dismiss`。
/// 往下拖由 `DragTracker` 认，在这一层哪里拖都行：面板跟着手往下走，整块拖出去就收起；往上拉过头越拉越拉不动；面板里的内容能上下滚时先滚内容。
/// 松手时按速度算出会滑到哪：露出来不到 3/4 就滑出去收起，否则弹回去
public struct BottomPanel<Content: View>: View {
    private let dismissible: Bool
    private let content: Content
    @EnvironmentObject private var modal: ModalPresentation
    /// 面板往下移开了多远：0 是全露出来，整个面板高是全出去了，往上拉过头时是负的
    @State private var drop: CGFloat = 0
    /// 正拖着时，开始拖那一刻面板移开了多少；没在拖时为 nil
    @State private var dragStart: CGFloat?
    @State private var panelHeight: CGFloat = 0
    /// 放面板的地方离屏幕底边多远（底部横条，键盘弹着时是键盘）
    @State private var bottomInset: CGFloat = 0

    public init(dismissible: Bool = true, @ViewBuilder content: () -> Content) {
        self.dismissible = dismissible
        self.content = content()
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            if modal.isShown {
                Rectangle()
                    .fill(Theme.panelScrim)
                    .opacity(shown)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { close() }
                    .accessibilityHidden(true)
                    .transition(.opacity)
                    .zIndex(0)
                panel
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { panelHeight = $0 }
                    .offset(y: drop)
                    .transition(ModalMotion.sheet)
                    .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .background {
            DragTracker(axis: .vertical, enabled: dismissible, onBegan: began, onChanged: dragged, onEnded: released)
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.safeAreaInsets.bottom }) { bottomInset = $0 }
        .onReach(panelHeight, of: drop) { modal.dismiss() }
        .accessibilityAction(.escape) { close() }
    }

    private var panel: some View {
        FitScroll {
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(EdgeInsets(top: 22, leading: 20, bottom: 24, trailing: 20))
        }
        .pageWidth()
        .background {
            // 面板停在底部横条上面；底色往下多画出横条那么高，铺到屏幕底边，横条那一截也是面板
            UnevenRoundedRectangle(topLeadingRadius: panelRadius, topTrailingRadius: panelRadius)
                .fill(Theme.dialogSurface)
                .padding(.bottom, -bottomInset)
        }
    }

    /// 面板露出来几成，遮罩跟着变淡
    private var shown: CGFloat {
        panelHeight > 0 ? min(max(1 - drop / panelHeight, 0), 1) : 1
    }

    private func began() {
        dragStart = drop
    }

    /// 手指从开始拖的地方竖着走了 moved（往下是正）：面板跟着走，往上拉过全露出来的位置时有阻力，往下最多整块出去
    private func dragged(_ moved: CGFloat) {
        guard let start = dragStart, panelHeight > 0 else { return }
        let position = start + moved
        drop = position < 0 ? DragSettle.resisted(position, dimension: panelHeight) : min(position, panelHeight)
    }

    /// 松手时手指的竖向速度是 velocity（往下是正）
    private func released(_ velocity: CGFloat) {
        guard dragStart != nil, panelHeight > 0 else { return }
        dragStart = nil
        let landing = DragSettle.projected(drop, velocity: velocity)
        let target = landing > panelHeight * panelDismissFraction ? panelHeight : 0
        withAnimation(DragSettle.spring(from: drop, to: target, velocity: velocity)) { drop = target }
    }

    /// 点遮罩、读屏的"返回"手势：能关时才收起
    private func close() {
        if dismissible { modal.dismiss() }
    }
}
