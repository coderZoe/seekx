import SwiftUI

/// 正文里从上往下排的几块，宽度照给的来，高度各照各的内容，每块只量一次。
/// 不用 VStack、HStack 和 `frame(maxWidth: .infinity)`：它们分配空间时会把里面的内容反复量几遍，引用、列表一层套一层时遍数按层数相乘，
/// 套六七层就要排几秒（2026-12-22 在 iOS 17 上量过）
struct ContentStack: Layout {
    var spacing: CGFloat = 0
    /// 宽度照最宽的那一块，不占满给的宽度
    var hugsWidth = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(Self.child(proposal)) }
        let widest = sizes.map(\.width).max() ?? 0
        let gaps = spacing * CGFloat(max(subviews.count - 1, 0))
        return CGSize(width: hugsWidth ? widest : proposal.width ?? widest, height: sizes.reduce(gaps) { $0 + $1.height })
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for subview in subviews {
            subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: Self.child(proposal))
            y += subview.sizeThatFits(Self.child(proposal)).height + spacing
        }
    }

    // 外面都按左上角对齐，不用再去问里面每一块的对齐位置和间距
    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? { nil }
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? { nil }
    func spacing(subviews: Subviews, cache: inout ()) -> ViewSpacing { ViewSpacing() }

    private static func child(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: proposal.width, height: nil)
    }
}

/// 列表的一项：前面 indent 宽的一格放序号或圆点，后面是内容，每样只量一次，原因见 `ContentStack`
struct ListItemLayout: Layout {
    let indent: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let content = subviews[1].sizeThatFits(inside(proposal))
        return CGSize(width: indent + content.width, height: max(content.height, subviews[0].sizeThatFits(.unspecified).height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: .unspecified)
        subviews[1].place(at: CGPoint(x: bounds.minX + indent, y: bounds.minY), proposal: inside(proposal))
    }

    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? { nil }
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? { nil }
    func spacing(subviews: Subviews, cache: inout ()) -> ViewSpacing { ViewSpacing() }

    private func inside(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: proposal.width.map { max($0 - indent, 0) }, height: nil)
    }
}
