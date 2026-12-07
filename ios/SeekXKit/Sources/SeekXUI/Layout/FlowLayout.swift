import SwiftUI

/// 从左到右一个挨一个排，一行放不下就换到下一行；每一项都按自己完整的大小放，比一整行还宽的压到一行宽
public struct FlowLayout: Layout {
    private let spacing: CGFloat
    private let lineSpacing: CGFloat

    public init(spacing: CGFloat = 8, lineSpacing: CGFloat = 8) {
        self.spacing = spacing
        self.lineSpacing = lineSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let placed = arrange(subviews, width: width)
        let used = placed.map(\.frame.maxX).max() ?? 0
        return CGSize(width: proposal.width ?? used, height: placed.map(\.frame.maxY).max() ?? 0)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for item in arrange(subviews, width: bounds.width) {
            subviews[item.index].place(
                at: CGPoint(x: bounds.minX + item.frame.minX, y: bounds.minY + item.frame.minY),
                proposal: ProposedViewSize(item.frame.size)
            )
        }
    }

    /// 每一项放在哪：一行里的项上下居中
    private func arrange(_ subviews: Subviews, width: CGFloat) -> [(index: Int, frame: CGRect)] {
        var rows: [[(index: Int, size: CGSize)]] = [[]]
        var x: CGFloat = 0
        for index in subviews.indices {
            var size = subviews[index].sizeThatFits(.unspecified)
            if size.width > width {
                size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
            }
            if !rows[rows.count - 1].isEmpty, x + spacing + size.width > width {
                rows.append([])
                x = 0
            }
            x += (rows[rows.count - 1].isEmpty ? 0 : spacing) + size.width
            rows[rows.count - 1].append((index, size))
        }
        var placed: [(index: Int, frame: CGRect)] = []
        var y: CGFloat = 0
        for row in rows where !row.isEmpty {
            let height = row.map(\.size.height).max() ?? 0
            var left: CGFloat = 0
            for item in row {
                placed.append((item.index, CGRect(x: left, y: y + (height - item.size.height) / 2, width: item.size.width, height: item.size.height)))
                left += item.size.width + spacing
            }
            y += height + lineSpacing
        }
        return placed
    }
}
