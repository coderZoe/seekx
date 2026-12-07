import SwiftUI

private let sideRadius: CGFloat = 22
private let space = "sidePanel"

/// 从左边滑出、贴着左边的面板，宽 width，放不下时上下滚动；点遮罩、往左拖都能收起。放在 `.modal` 里，里面要关时调 `ModalPresentation.dismiss`。
/// 往左拖用系统的横向滚动来做：面板是横着两页里的第一页，往左滚到第二页就是收起；横拖还是竖拖由系统分辨，开始拖了手指下的那一行就不算点。
/// 面板里的内容放得下时竖着也跟手回弹，和系统的列表一样，竖着拖也不算点
public struct SidePanel<Content: View>: View {
    private let width: CGFloat
    private let content: Content
    @Environment(ModalPresentation.self) private var modal
    @State private var page: Int? = Page.open
    /// 面板露出来几成，遮罩跟着变淡
    @State private var shown: CGFloat = 1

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
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        panel.id(Page.open)
                        Color.clear.frame(width: width).id(Page.closed)
                    }
                    .scrollTargetLayout()
                }
                .frame(width: width)
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $page)
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .transition(.move(edge: .leading))
                .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .coordinateSpace(.named(space))
        .onChange(of: page) { _, now in
            if now == Page.closed { modal.dismiss() }
        }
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
        .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .named(space)).minX }) { x in
            shown = min(max(1 + x / width, 0), 1)
        }
    }
}

/// 横着两页：面板，和面板收起后的空白
private enum Page {
    static let open = 0
    static let closed = 1
}
