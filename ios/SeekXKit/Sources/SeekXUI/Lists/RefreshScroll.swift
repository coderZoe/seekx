import SwiftUI

private let space = "refresh"

extension CoordinateSpace {
    /// 页面滚动区域（`RefreshScroll`）的坐标：量里面的东西滚到了哪
    public static let refreshScroll = CoordinateSpace.named(space)
}

extension EnvironmentValues {
    /// 所在的 `RefreshScroll` 露出来的大小，不在里面时为 nil
    @Entry var scrollViewport: CGSize?
}

extension View {
    /// 和所在的 `RefreshScroll` 露出来的一样高，按 alignment 摆在里面：列表空着、出错、正在取时的那一块放在中间，照样能下拉刷新
    public func fillsScrollViewport(alignment: Alignment = .center) -> some View {
        modifier(ViewportFill(alignment: alignment))
    }
}

private struct ViewportFill: ViewModifier {
    let alignment: Alignment
    @Environment(\.scrollViewport) private var viewport

    func body(content: Content) -> some View {
        content.frame(height: viewport?.height, alignment: alignment)
    }
}

/// 能下拉刷新的列表：往下拉时内容跟着手指往下挪（系统列表自带的回弹），露出上面的细线圆弧，拉够了就开始刷新（`PullRefresh`）；
/// indicatorTop 是内容最上面被别的东西压住多高，indicatorColor 是圆弧的颜色，refresh 等刷新做完再返回，为 nil 时不能下拉刷新，往下拉只是回弹；
/// scrolled 是内容往上滚过、最上面藏到了上沿后面，顶栏靠它画分界线
public struct RefreshScroll<Content: View>: View {
    private let indicatorTop: CGFloat
    private let indicatorColor: ThemeColor
    @Binding private var scrolled: Bool
    private let refresh: (() async -> Void)?
    private let content: (ScrollViewProxy) -> Content
    @StateObject private var pull = PullRefresh()

    public init(
        indicatorTop: CGFloat = 0,
        indicatorColor: ThemeColor = Theme.primary,
        scrolled: Binding<Bool> = .constant(false),
        refresh: (() async -> Void)?,
        @ViewBuilder content: @escaping (ScrollViewProxy) -> Content
    ) {
        self.indicatorTop = indicatorTop
        self.indicatorColor = indicatorColor
        _scrolled = scrolled
        self.refresh = refresh
        self.content = content
    }

    public var body: some View {
        GeometryReader { viewport in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 0)
                            .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .refreshScroll).minY }) { top in
                                pull.pull(top, refresh: refresh)
                                if scrolled != (top < 0) { scrolled = top < 0 }
                            }
                        content(proxy)
                    }
                    // 刷新时内容停在圆弧下面：顶上让出一截
                    .padding(.top, pull.hold)
                    .environment(\.scrollViewport, viewport.size)
                }
                .coordinateSpace(name: space)
                .overlay(alignment: .top) {
                    if refresh != nil { RefreshIndicator(pull, top: indicatorTop, color: indicatorColor) }
                }
                .onDisappear { scrolled = false }
            }
        }
    }
}
