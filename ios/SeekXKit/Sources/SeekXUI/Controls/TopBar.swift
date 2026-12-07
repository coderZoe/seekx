import SwiftUI

/// 顶栏的高度，不算状态栏
public let topBarHeight: CGFloat = 50

private let barPadding: CGFloat = 4

/// 居中的标题和两边按钮之间至少留多宽
nonisolated private let titleGap: CGFloat = 8

/// 底边那道细线出现和消失的时长
private let lineFade = Animation.linear(duration: 0.15)

/// 顶栏：高 50，左边是 navigation，右边是 actions，标题放在整条正中间，放不下时往空的那边挪，再放不下就省略；
/// centered 为 false 时标题从左边按钮后面开始、占满中间；底色 color 默认和页面一样，铺到状态栏下面；lined 为 true 时底边渐显一道细线
public struct TopBar<Title: View, Navigation: View, Actions: View>: View {
    private let centered: Bool
    private let lined: Bool
    private let color: ThemeColor
    private let height: CGFloat
    private let title: Title
    private let navigation: Navigation
    private let actions: Actions

    public init(
        centered: Bool = true,
        lined: Bool = false,
        color: ThemeColor = Theme.surface,
        height: CGFloat = topBarHeight,
        @ViewBuilder title: () -> Title,
        @ViewBuilder navigation: () -> Navigation,
        @ViewBuilder actions: () -> Actions
    ) {
        self.centered = centered
        self.lined = lined
        self.color = color
        self.height = height
        self.title = title()
        self.navigation = navigation()
        self.actions = actions()
    }

    public var body: some View {
        // 三格各包一层：没有按钮的那一格也算一块，排版时总是左、中、右三块
        BarLayout(centered: centered, minHeight: height) {
            HStack(spacing: 0) { navigation }
            HStack(spacing: 0) { title }
                .lineLimit(1)
                .accessibilityShowsLargeContentViewer()
                .frame(maxWidth: centered ? nil : .infinity, alignment: centered ? .center : .leading)
            HStack(spacing: 0) { actions }
        }
        .padding(.horizontal, barPadding)
        .textStyle(.titleLarge)
        .barTextSize()
        .foregroundStyle(Theme.onSurface)
        .background(color, ignoresSafeAreaEdges: .top)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 1)
                .opacity(lined ? 1 : 0)
                .animation(lineFade, value: lined)
        }
    }
}

extension TopBar where Actions == EmptyView {
    public init(centered: Bool = true, lined: Bool = false, color: ThemeColor = Theme.surface, height: CGFloat = topBarHeight, @ViewBuilder title: () -> Title, @ViewBuilder navigation: () -> Navigation) {
        self.init(centered: centered, lined: lined, color: color, height: height, title: title, navigation: navigation, actions: { EmptyView() })
    }
}

extension TopBar where Navigation == EmptyView {
    public init(centered: Bool = true, lined: Bool = false, color: ThemeColor = Theme.surface, height: CGFloat = topBarHeight, @ViewBuilder title: () -> Title, @ViewBuilder actions: () -> Actions) {
        self.init(centered: centered, lined: lined, color: color, height: height, title: title, navigation: { EmptyView() }, actions: actions)
    }
}

extension TopBar where Navigation == EmptyView, Actions == EmptyView {
    public init(centered: Bool = true, lined: Bool = false, color: ThemeColor = Theme.surface, height: CGFloat = topBarHeight, @ViewBuilder title: () -> Title) {
        self.init(centered: centered, lined: lined, color: color, height: height, title: title, navigation: { EmptyView() }, actions: { EmptyView() })
    }
}

/// 顶栏左边的返回：细线的"‹"
public struct BackButton: View {
    private let label: String
    private let action: () -> Void

    public init(label: String = "返回", action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    public var body: some View {
        PlainIconButton(label, action: action) { Image(icon: .back) }
    }
}

/// 左边按钮、标题、右边按钮排成一条：居中时标题能用两边按钮之间的全部宽度，尽量对准整条的中线
private struct BarLayout: Layout {
    let centered: Bool
    let minHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = proposal.width ?? sizes.reduce(0) { $0 + $1.width }
        return CGSize(width: width, height: max(minHeight, sizes.map(\.height).max() ?? 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let navigation = subviews[0].sizeThatFits(.unspecified)
        let actions = subviews[2].sizeThatFits(.unspecified)
        let gap = centered ? titleGap : 0
        let start = navigation.width + gap
        let room = max(0, bounds.width - actions.width - gap - start)
        let title = subviews[1].sizeThatFits(ProposedViewSize(width: room, height: nil))
        let titleWidth = centered ? min(title.width, room) : room
        let titleX = centered ? min(max((bounds.width - titleWidth) / 2, start), start + room - titleWidth) : start
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
        subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        subviews[1].place(at: CGPoint(x: bounds.minX + titleX, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: titleWidth, height: nil))
    }
}
