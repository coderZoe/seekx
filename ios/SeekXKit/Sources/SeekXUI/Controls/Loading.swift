import SwiftUI

private let spinnerSize: CGFloat = 22
private let noteSpinnerSize: CGFloat = 14
private let endRule: CGFloat = 24

/// 圆弧的线宽占它大小的几成：22 的转圈线宽 2.2，按钮里 16 的线宽 1.6。下拉刷新的圆弧也按它画，粗细一样
let arcStroke: CGFloat = 0.1

/// 转圈的转法，和 Android 一样：6 秒一轮，匀速转 1080 度，每 1.5 秒再用 0.3 秒往前跳 90 度；圆弧前 3 秒从一成圈匀速长到 0.87 圈，后 3 秒缓下来缩回去
enum Spin {
    static let cycle: TimeInterval = 6
    static let cycleTurn = 1080.0
    static let jumpEvery: TimeInterval = 1.5
    static let jumpDuration: TimeInterval = 0.3
    static let jump = 90.0
    static let shortest = 0.1
    static let longest = 0.87
    static let shrink = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.2, y: 0), endControlPoint: UnitPoint(x: 0, y: 1))

    /// 出现 t 秒时圆弧的起点转到了哪：从三点钟方向起顺时针的度数
    static func turn(_ t: TimeInterval) -> Double {
        let inCycle = t.truncatingRemainder(dividingBy: cycle)
        let jumps = min((inCycle / jumpEvery).rounded(.down), 3)
        let jumping = min((inCycle - jumps * jumpEvery) / jumpDuration, 1)
        return cycleTurn * inCycle / cycle + (jumps + jumping) * jump
    }

    /// 出现 t 秒时圆弧有一圈的几成长
    static func sweep(_ t: TimeInterval) -> Double {
        let half = cycle / 2
        let inCycle = t.truncatingRemainder(dividingBy: cycle)
        if inCycle < half {
            return shortest + (longest - shortest) * inCycle / half
        }
        return longest - (longest - shortest) * shrink.value(at: (inCycle - half) / half)
    }
}

/// 一段圆弧：从 start（三点钟方向起顺时针的度数）起顺时针画一圈的 share 成，贴着方框里面，线宽 width 时往里收半个线宽
struct ArcShape: Shape {
    var start: Double
    var share: Double
    var width: CGFloat

    func path(in rect: CGRect) -> Path {
        let inner = rect.insetBy(dx: width / 2, dy: width / 2)
        var path = Path()
        path.addArc(
            center: CGPoint(x: inner.midX, y: inner.midY),
            radius: min(inner.width, inner.height) / 2,
            startAngle: .degrees(start),
            endAngle: .degrees(start + share * 360),
            clockwise: false
        )
        return path
    }
}

/// 加载中的转圈：一段圆头的细线圆弧转着，一伸一缩；color 为 nil 时跟着外面的字色
public struct ArcSpinner: View {
    private let size: CGFloat
    private let color: Color?
    @State private var shown = Date.now

    public init(size: CGFloat, color: Color? = nil) {
        self.size = size
        self.color = color
    }

    public var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSince(shown)
            let width = size * arcStroke
            let arc = ArcShape(start: Spin.turn(t), share: Spin.sweep(t), width: width)
                .stroke(style: StrokeStyle(lineWidth: width, lineCap: .round))
            if let color {
                arc.foregroundStyle(color)
            } else {
                arc
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("正在加载")
    }
}

/// 整页正在加载时中间那个转圈：主色的细线圆弧
public struct Spinner: View {
    public init() {}

    public var body: some View {
        ArcSpinner(size: spinnerSize, color: Theme.primary.color)
    }
}

/// 一行"正在做什么"：一个小圈，后面一行灰色小字
public struct ProgressNote: View {
    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        HStack(spacing: 8) {
            ArcSpinner(size: noteSpinnerSize)
            Text(text).textStyle(.bodySmall)
        }
        .foregroundStyle(Theme.outline)
    }
}

/// 列表边上正在取更多内容："正在加载…"，在给的宽度里居中
public struct ListLoading: View {
    public init() {}

    public var body: some View {
        ProgressNote("正在加载…")
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
    }
}

/// 列表的结尾：一行灰色小字，两边各一小段细线，在给的宽度里居中；action 不为 nil 时这一行可以点
public struct ListEnd: View {
    private let text: String
    private let action: (() -> Void)?

    public init(_ text: String, action: (() -> Void)? = nil) {
        self.text = text
        self.action = action
    }

    public var body: some View {
        if let action {
            Button(action: action) { line }.buttonStyle(.plainFade)
        } else {
            line
        }
    }

    private var line: some View {
        HStack(spacing: 12) {
            Rectangle().fill(Theme.hairline).frame(width: endRule, height: 1)
            Text(text).textStyle(.bodySmall).foregroundStyle(Theme.outline)
            Rectangle().fill(Theme.hairline).frame(width: endRule, height: 1)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }
}

/// 列表里的一行灰色小字；action 不为 nil 时后面跟一个主色的操作，整行都能点
public struct ListNote: View {
    private let text: String
    private let action: (label: String, perform: () -> Void)?

    public init(_ text: String, action: String? = nil, perform: @escaping () -> Void = {}) {
        self.text = text
        self.action = action.map { ($0, perform) }
    }

    public var body: some View {
        if let action {
            Button(action: action.perform) { note(action.label) }
                .buttonStyle(.highlight)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        } else {
            note(nil)
        }
    }

    private func note(_ label: String?) -> some View {
        var line = AttributedString(text)
        if let label {
            var tail = AttributedString(" · " + label)
            tail.foregroundColor = Theme.primary.color
            line += tail
        }
        return Text(line)
            .textStyle(.bodySmall)
            .foregroundStyle(Theme.onSurfaceVariant)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
    }
}
