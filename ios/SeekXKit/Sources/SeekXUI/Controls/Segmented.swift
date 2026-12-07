import SwiftUI

private let trackRadius: CGFloat = 9
private let thumbRadius: CGFloat = 7
private let thumbShadow: CGFloat = 1
private let trackPadding: CGFloat = 2
nonisolated private let segmentPaddingH: CGFloat = 11
private let segmentPaddingV: CGFloat = 5

/// 选中块滑过去的弹簧：稍微有一点回弹，和 iPhone 的分段控件差不多快
private let thumbSlide = Animation.spring(response: 0.31, dampingFraction: 0.82)

/// 几个选项里选一个，像 iPhone 的分段控件：选中的那一段浮起，换选项时这一块滑过去；
/// 每段一样宽，按最宽的选项加粗后算，fills 为 true 时占满给的宽度、各段平分
public struct Segmented<Option: Hashable>: View {
    private let options: [Option]
    @Binding private var selected: Option
    private let label: (Option) -> String
    private let fills: Bool

    public init(_ options: [Option], selected: Binding<Option>, fills: Bool = false, label: @escaping (Option) -> String) {
        self.options = options
        self._selected = selected
        self.fills = fills
        self.label = label
    }

    public var body: some View {
        SegmentRow(position: Double(options.firstIndex(of: selected) ?? 0), fills: fills) {
            RoundedRectangle(cornerRadius: thumbRadius)
                .fill(Theme.segmentThumb)
                .shadow(color: .black.opacity(0.12), radius: thumbShadow, y: thumbShadow / 2)
            ForEach(options, id: \.self) { option in
                segment(option)
            }
        }
        .animation(thumbSlide, value: selected)
        .padding(trackPadding)
        .background(Theme.segmentTrack, in: RoundedRectangle(cornerRadius: trackRadius))
    }

    private func segment(_ option: Option) -> some View {
        let on = option == selected
        return Button { selected = option } label: {
            ZStack {
                // 按加粗后的宽度占位，选中时字变粗也不挤
                Text(label(option)).textStyle(.labelLarge).fontWeight(.semibold).hidden()
                Text(label(option))
                    .textStyle(.labelLarge)
                    .fontWeight(on ? .semibold : .regular)
                    .foregroundStyle(on ? Theme.onSurface : Theme.onSurfaceVariant)
            }
            .lineLimit(1)
            .padding(.vertical, segmentPaddingV)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plainFade)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// 选中块和各段：每段一样宽，选中块停在第 position 段（滑动时在两段之间）
private struct SegmentRow: Layout, Animatable {
    var position: Double
    let fills: Bool

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    private func segmentSize(_ proposal: ProposedViewSize, _ segments: LayoutSubviews) -> CGSize {
        let sizes = segments.map { $0.sizeThatFits(.unspecified) }
        let widest = (sizes.map(\.width).max() ?? 0) + 2 * segmentPaddingH
        let shared = fills ? (proposal.width ?? 0) / CGFloat(max(segments.count, 1)) : 0
        return CGSize(width: max(widest, shared), height: sizes.map(\.height).max() ?? 0)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let segments = subviews.dropFirst()
        let size = segmentSize(proposal, segments)
        return CGSize(width: size.width * CGFloat(segments.count), height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let segments = subviews.dropFirst()
        let size = segmentSize(proposal, segments)
        subviews[0].place(at: CGPoint(x: bounds.minX + size.width * position, y: bounds.minY), proposal: ProposedViewSize(size))
        for (index, segment) in segments.enumerated() {
            segment.place(at: CGPoint(x: bounds.minX + size.width * CGFloat(index), y: bounds.minY), proposal: ProposedViewSize(size))
        }
    }
}
