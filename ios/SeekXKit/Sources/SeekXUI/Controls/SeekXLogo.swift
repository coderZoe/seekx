import SwiftUI

/// 画布：左右各留 66、上 100 下 56，放得下转动时往外的波纹和上下浮动
private let viewLeft: CGFloat = 66
private let viewTop: CGFloat = 100
private let viewWidth: CGFloat = 132
private let viewHeight: CGFloat = 156

private let faceRadius: CGFloat = 50
private let leftEye = CGRect(x: -27.1, y: -23.4, width: 14.6, height: 27)
private let rightEye = CGRect(x: 12.5, y: -23.4, width: 14.6, height: 27)
private let eyeRadius: CGFloat = 7.3

/// 竹蜻蜓的轴，细杆从头顶 y=-50 连到这里
private let hubY: CGFloat = -67
private let hubRadius: CGFloat = 5.2
private let stemWidth: CGFloat = 5
private let bladeThickness: CGFloat = 8.5

/// 转动时叶尖走的椭圆：转到 45 度时正好落在标志上的 (±27, -67±9.5)
private let bladeReachX: CGFloat = 27 * 2.0.squareRoot()
private let bladeReachY: CGFloat = 9.5 * 2.0.squareRoot()
private let restAngle = CGFloat.pi / 4

/// 两边的弧：圆心在轴上，半径 38.5 和 47.7，上下各伸到离轴 13
private let restArcs: [CGFloat] = [38.5, 47.7]
private let arcReach: CGFloat = 13
private let arcWidth: CGFloat = 4.6

/// 转一下：1.8 秒转 4 圈，越转越慢，停在标志的样子；出现后等 0.15 秒再转
private let spinDuration: TimeInterval = 1.8
private let spinTurns: CGFloat = 4
private let spinDelay: Duration = .milliseconds(150)

/// 转的时候往外的波纹：从半径 40 走到 60，每道走完一程要转动时长的 0.55，两道相隔 0.28；上下张开的角度一样
private let rippleFrom: CGFloat = 40
private let rippleTravel: CGFloat = 20
private let rippleSpan: CGFloat = 0.55
private let rippleGap: CGFloat = 0.28
private let rippleOpening: CGFloat = 0.32
private let rippleAlpha: CGFloat = 0.95

/// 标志上的两道弧在转动开头隐去、快停下时回来
private let restFadeOut: CGFloat = 0.08
private let restFadeIn: CGFloat = 0.78

/// 停下以后脸轻轻上下浮：4.2 秒一个来回，上下各 2.6
private let floatPeriod: TimeInterval = 4.2
private let floatHeight: CGFloat = 2.6

/// SeekX 的标志：站点的圆脸，头顶一个竹蜻蜓，两边各两道转动的弧。宽高比 132:156，按给的大小放在正中。
/// animated 为 true 时一出现竹蜻蜓就转 4 圈慢慢停下，转的时候两边的弧变成一道道往外淡出的波纹，停下以后上下轻轻浮；点一下再转一次。
/// 系统设置里减弱动态效果时不动
public struct SeekXLogo: View {
    private let animated: Bool
    @State private var spunAt: Date?
    @State private var shownAt = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    public init(animated: Bool = true) {
        self.animated = animated
    }

    public var body: some View {
        let moving = animated && !reduceMotion
        TimelineView(.animation(paused: !moving)) { timeline in
            Canvas { context, size in
                let progress = spunAt.map { min(max(timeline.date.timeIntervalSince($0) / spinDuration, 0), 1) } ?? (moving ? 0 : 1)
                let phase = timeline.date.timeIntervalSince(shownAt) / floatPeriod
                let lift = moving ? floatHeight * sin(2 * .pi * phase) : 0
                draw(in: &context, size: size, progress: progress, lift: lift)
            }
        }
        .aspectRatio(viewWidth / viewHeight, contentMode: .fit)
        .contentShape(Rectangle())
        .onTapGesture { if moving { spunAt = .now } }
        .task(id: moving) {
            guard moving else { return }
            try? await Task.sleep(for: spinDelay)
            guard !Task.isCancelled else { return }
            spunAt = .now
        }
        .accessibilityHidden(true)
    }

    /// 按转动进度 progress（0 到 1，1 是停着）画标志，整个往下挪 lift
    private func draw(in context: inout GraphicsContext, size: CGSize, progress: CGFloat, lift: CGFloat) {
        let ink = Theme.logoInk.shade(colorScheme == .dark ? .dark : .light)
        let arc = Theme.logoArc.shade(colorScheme == .dark ? .dark : .light)
        let scale = min(size.width / viewWidth, size.height / viewHeight)
        context.translateBy(x: (size.width - viewWidth * scale) / 2 + viewLeft * scale, y: (size.height - viewHeight * scale) / 2 + (viewTop + lift) * scale)
        context.scaleBy(x: scale, y: scale)

        let restAlpha: CGFloat = switch progress {
        case 1...: 1
        case ..<restFadeOut: 1 - progress / restFadeOut
        case restFadeIn...: (progress - restFadeIn) / (1 - restFadeIn)
        default: 0
        }
        for radius in restArcs {
            arcPair(&context, radius: radius, reach: arcReach, color: arc, alpha: restAlpha)
        }
        if progress < 1 {
            for i in 0..<2 {
                let q = (progress - CGFloat(i) * rippleGap) / rippleSpan
                if q > 0, q < 1 {
                    let radius = rippleFrom + rippleTravel * q
                    arcPair(&context, radius: radius, reach: radius * rippleOpening, color: arc, alpha: (1 - q) * rippleAlpha)
                }
            }
        }
        var stem = Path()
        stem.move(to: CGPoint(x: 0, y: -faceRadius))
        stem.addLine(to: CGPoint(x: 0, y: hubY))
        context.stroke(stem, with: .color(Color(uiColor: ink)), style: StrokeStyle(lineWidth: stemWidth, lineCap: .round))
        let eased = 1 - pow(1 - progress, 3)
        let turn = restAngle - spinTurns * 2 * .pi * (1 - eased)
        for k in 0..<4 {
            blade(&context, angle: turn + CGFloat(k) * .pi / 2, ink: ink)
        }
        context.fill(Path(ellipseIn: CGRect(x: -hubRadius, y: hubY - hubRadius, width: hubRadius * 2, height: hubRadius * 2)), with: .color(Color(uiColor: ink)))
        context.fill(face, with: .color(Color(uiColor: ink)), style: FillStyle(eoFill: true))
    }

    /// 轴两边对称的一对弧，上下各伸到离轴 reach
    private func arcPair(_ context: inout GraphicsContext, radius: CGFloat, reach: CGFloat, color: UIColor, alpha: CGFloat) {
        guard alpha > 0 else { return }
        let opening = Angle(radians: asin(reach / radius))
        let center = CGPoint(x: 0, y: hubY)
        var path = Path()
        path.addArc(center: center, radius: radius, startAngle: -opening, endAngle: opening, clockwise: false)
        path.move(to: CGPoint(x: center.x + radius * cos(.pi - opening.radians), y: center.y + radius * sin(.pi - opening.radians)))
        path.addArc(center: center, radius: radius, startAngle: .radians(.pi) - opening, endAngle: .radians(.pi) + opening, clockwise: false)
        context.stroke(path, with: .color(Color(uiColor: color.scaledAlpha(alpha))), style: StrokeStyle(lineWidth: arcWidth, lineCap: .round))
    }

    /// 一片桨叶：从轴伸到 angle 方向的叶尖的椭圆
    private func blade(_ context: inout GraphicsContext, angle: CGFloat, ink: UIColor) {
        let tip = CGPoint(x: bladeReachX * cos(angle), y: bladeReachY * sin(angle))
        let length = hypot(tip.x, tip.y)
        let center = CGPoint(x: tip.x / 2, y: hubY + tip.y / 2)
        let oval = Path(ellipseIn: CGRect(x: -length / 2, y: -bladeThickness / 2, width: length, height: bladeThickness))
        let placed = oval.applying(CGAffineTransform(rotationAngle: atan2(tip.y, tip.x)).concatenating(CGAffineTransform(translationX: center.x, y: center.y)))
        context.fill(placed, with: .color(Color(uiColor: ink)))
    }

    /// 圆脸，两只眼睛挖空
    private var face: Path {
        var path = Path(ellipseIn: CGRect(x: -faceRadius, y: -faceRadius, width: faceRadius * 2, height: faceRadius * 2))
        path.addRoundedRect(in: leftEye, cornerSize: CGSize(width: eyeRadius, height: eyeRadius))
        path.addRoundedRect(in: rightEye, cornerSize: CGSize(width: eyeRadius, height: eyeRadius))
        return path
    }
}
