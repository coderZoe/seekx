import SwiftUI

/// 灰块变亮再变暗一次的时间
private let pulsePeriod: TimeInterval = 1.6

/// 灰块最暗时的不透明度
private let pulseLow = 0.45

private let boneRadius: CGFloat = 5

/// 一行字的灰条上下各空出的高度，灰条比字矮一点才像一行字
private let lineInset: CGFloat = 3

/// 往返一次的亮度：从 1 渐暗到最暗再渐亮回来，两头慢中间快；所有灰块按同一个钟算，一起呼吸
private let pulseCurve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.4, y: 0), endControlPoint: UnitPoint(x: 0.2, y: 1))

private func pulse(at date: Date) -> Double {
    let phase = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: pulsePeriod) / pulsePeriod
    let dimming = pulseCurve.value(at: phase < 0.5 ? phase * 2 : (1 - phase) * 2)
    return 1 - (1 - pulseLow) * dimming
}

extension EnvironmentValues {
    /// 占位区里的灰块要不要呼吸
    @Entry var skeletonActive = false
}

/// 还没取到内容时的占位区：里面的 `Bone` 一起缓慢地变亮变暗；active 变成 false 时停下，系统设置里减弱动态效果时不动
public struct Skeleton<Content: View>: View {
    private let active: Bool
    private let content: Content

    public init(active: Bool = true, @ViewBuilder content: () -> Content) {
        self.active = active
        self.content = content()
    }

    public var body: some View {
        content.environment(\.skeletonActive, active)
    }
}

/// 一个灰块，颜色是所在位置字色的淡色，大小由外面定；在 `Skeleton` 里跟着一起呼吸，呼吸时只重画
public struct Bone<S: Shape>: View {
    private let shape: S
    @Environment(\.skeletonActive) private var active
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ shape: S) {
        self.shape = shape
    }

    public var body: some View {
        TimelineView(.animation(paused: !active || reduceMotion)) { timeline in
            shape
                .fill(.foreground.opacity(0.1))
                .opacity(active && !reduceMotion ? pulse(at: timeline.date) : 1)
        }
        .accessibilityHidden(true)
    }
}

extension Bone where S == RoundedRectangle {
    public init() {
        self.init(RoundedRectangle(cornerRadius: boneRadius))
    }
}

/// 一行字的占位：和 style 的一行一样高，宽度由外面定，换成真的字时上下不跳
public struct TextBone: View {
    private let style: TextStyle
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ style: TextStyle) {
        self.style = style
    }

    public var body: some View {
        Bone()
            .padding(.vertical, lineInset)
            .frame(height: style.lineHeight * typeSize.textScale)
    }
}

/// 头像的占位
public struct AvatarBone: View {
    private let size: CGFloat

    public init(size: CGFloat) {
        self.size = size
    }

    public var body: some View {
        Bone(Circle()).frame(width: size, height: size)
    }
}

private let barHeight: CGFloat = 6

/// 进度条：圆头细条，浅灰底槽，走过的部分是 color；fraction 是 0 到 1，不是 0 但很小时至少画一个圆点
public struct ProgressBar: View {
    private let fraction: Double
    private let color: ThemeColor

    public init(fraction: Double, color: ThemeColor = Theme.primary) {
        self.fraction = fraction
        self.color = color
    }

    public var body: some View {
        Capsule()
            .fill(Theme.controlTrack)
            .frame(height: barHeight)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    let filled = proxy.size.width * min(max(fraction, 0), 1)
                    if filled > 0 {
                        Capsule().fill(color).frame(width: max(filled, barHeight))
                    }
                }
            }
            .accessibilityElement()
            .accessibilityValue(String(format: "%.0f%%", min(max(fraction, 0), 1) * 100))
    }
}

/// 一个整页操作：按钮文字和点击后做的事
public struct StatusAction {
    let label: String
    let action: () -> Void

    public init(_ label: String, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }
}

private let statusBadge: CGFloat = 72
private let statusIcon: CGFloat = 32

/// 占满页面的状态提示：图标、标题、说明，可以带一个按钮
public struct StatusView: View {
    private let icon: Image
    private let title: String
    private let detail: String?
    private let action: StatusAction?

    public init(icon: Image, title: String, detail: String? = nil, action: StatusAction? = nil) {
        self.icon = icon
        self.title = title
        self.detail = detail
        self.action = action
    }

    public var body: some View {
        VStack(spacing: 0) {
            icon.sized(statusIcon)
                .foregroundStyle(Theme.onSurfaceVariant)
                .frame(width: statusBadge, height: statusBadge)
                .background(Theme.surfaceContainerHigh, in: Circle())
            Text(title)
                .textStyle(.titleMedium)
                .foregroundStyle(Theme.onSurface)
                .padding(.top, 20)
            if let detail {
                Text(detail)
                    .textStyle(.bodyMedium)
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .padding(.top, 8)
            }
            if let action {
                CapsuleButton(action.label, action: action.action).padding(.top, 24)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension View {
    /// 占满给它的宽度，自己只画靠左的 fraction（0 到 1）那么宽：占位的骨头按比例画长短
    public func widthFraction(_ fraction: CGFloat) -> some View {
        FractionWidth(fraction: fraction) { self }
    }
}

private struct FractionWidth: Layout {
    let fraction: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let height = subviews.first?.sizeThatFits(ProposedViewSize(width: width * fraction, height: proposal.height)).height ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width * fraction, height: bounds.height))
    }
}
