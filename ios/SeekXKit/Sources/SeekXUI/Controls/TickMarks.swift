import SwiftUI

private let box: CGFloat = 20
private let boxCorner: CGFloat = 6
private let circle: CGFloat = 22
private let ring: CGFloat = 1.5
private let tick: CGFloat = 14

/// 勾的线宽占勾所在方块边长的比例：边长 24 时线宽 3
private let tickStroke: CGFloat = 3 / 24
private let tickAnimation = Animation.easeInOut(duration: 0.15)

/// 整行能点的勾选里方框和字隔多远
private let tickRowGap: CGFloat = 8

/// 勾出现时从这么大放大到原样
private let tickStartScale: CGFloat = 0.6

/// 整行能点的勾选：左边是方框，右边是 content
public struct TickRow<Content: View>: View {
    @Binding private var isOn: Bool
    private let content: Content

    public init(isOn: Binding<Bool>, @ViewBuilder content: () -> Content) {
        self._isOn = isOn
        self.content = content()
    }

    public var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: tickRowGap) {
                TickBox(checked: isOn)
                content
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// 方框打勾：每一项各自勾上、勾掉，只画样子，点击交给整行
public struct TickBox: View {
    private let checked: Bool

    public init(checked: Bool) {
        self.checked = checked
    }

    public var body: some View {
        TickMark(on: checked, shape: AnyShape(RoundedRectangle(cornerRadius: boxCorner)), size: box)
    }
}

/// 圆圈打勾：几项里只能选一个，和 `TickBox` 只差形状
public struct TickCircle: View {
    private let selected: Bool

    public init(selected: Bool) {
        self.selected = selected
    }

    public var body: some View {
        TickMark(on: selected, shape: AnyShape(Circle()), size: circle)
    }
}

/// 没选时是一圈细灰线，选中时是主色实心加白勾，勾从小放大着出现；不能点时整个变淡
private struct TickMark: View {
    let on: Bool
    let shape: AnyShape
    let size: CGFloat
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        ZStack {
            shape.fill(on ? Theme.primary.color : .clear)
            shape.stroke(on ? Theme.primary.color : Theme.faintMark.color, lineWidth: ring)
            TickPath()
                .stroke(Theme.onPrimary, style: StrokeStyle(lineWidth: tick * tickStroke, lineCap: .round, lineJoin: .round))
                .frame(width: tick, height: tick)
                .scaleEffect(on ? 1 : tickStartScale)
                .opacity(on ? 1 : 0)
        }
        .frame(width: size, height: size)
        .animation(tickAnimation, value: on)
        .opacity(isEnabled ? 1 : Theme.disabledAlpha)
    }
}

/// 勾：在 24 见方里从 (5, 12.5) 到 (9.5, 17) 再到 (19, 7.5)
private struct TickPath: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = rect.width / 24
        var path = Path()
        path.move(to: CGPoint(x: 5 * unit, y: 12.5 * unit))
        path.addLine(to: CGPoint(x: 9.5 * unit, y: 17 * unit))
        path.addLine(to: CGPoint(x: 19 * unit, y: 7.5 * unit))
        return path
    }
}
