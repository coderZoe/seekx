import SwiftUI

/// 按下效果：按下时立刻变，松手后渐渐回去
private let releaseAnimation = Animation.easeOut(duration: 0.15)

/// 按下时整个变淡：有底的按钮淡到 0.55（连底色、阴影带字，照苹果），只有字或只有图标的淡到 0.35（没有底色衬着，要更淡才看得出按下了）
public struct FadePressStyle: ButtonStyle {
    let pressedOpacity: Double

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .compositingGroup()
            .opacity(configuration.isPressed ? pressedOpacity : 1)
            .animation(configuration.isPressed ? nil : releaseAnimation, value: configuration.isPressed)
    }
}

/// 列表行、卡片这类整块能点的按下时：上面盖一层所在位置字色的淡色，浅底上变深、深底上变浅；形状由外面裁
public struct HighlightPressStyle: ButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                Rectangle()
                    .fill(.foreground.opacity(0.08))
                    .opacity(configuration.isPressed ? 1 : 0)
                    .animation(configuration.isPressed ? nil : releaseAnimation, value: configuration.isPressed)
                    .allowsHitTesting(false)
            }
    }
}

extension ButtonStyle where Self == FadePressStyle {
    /// 有底的按钮
    public static var fade: FadePressStyle { FadePressStyle(pressedOpacity: 0.55) }

    /// 只有字或只有图标的按钮
    public static var plainFade: FadePressStyle { FadePressStyle(pressedOpacity: 0.35) }
}

extension ButtonStyle where Self == HighlightPressStyle {
    /// 列表行、卡片
    public static var highlight: HighlightPressStyle { HighlightPressStyle() }
}

extension View {
    /// 能按到的范围至少 48 见方，内容在中间：和 Android 一样大，两端排出来的间距一样。
    /// 在 `compactTapTargets` 里按本来的大小排，能按到的范围照样往外扩到 48 见方
    public func minimumTapTarget() -> some View {
        modifier(MinimumTapTarget())
    }

    /// 里面的按钮按本来的大小排、不为了好按撑大，能按到的范围照样往外扩：卡片里的小按钮用，不撑高卡片
    func compactTapTargets() -> some View {
        environment(\.compactTapTargets, true)
    }
}

extension EnvironmentValues {
    @Entry var compactTapTargets = false
}

private struct MinimumTapTarget: ViewModifier {
    @Environment(\.compactTapTargets) private var compact

    func body(content: Content) -> some View {
        if compact {
            content.contentShape(TapArea())
        } else {
            content.frame(minWidth: tapTarget, minHeight: tapTarget).contentShape(Rectangle())
        }
    }
}

/// 能按到的范围：自己的大小往外扩到至少 48 见方
private struct TapArea: Shape {
    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: -max(0, (tapTarget - rect.width) / 2), dy: -max(0, (tapTarget - rect.height) / 2)))
    }
}

/// 能按到的范围最少多大
nonisolated let tapTarget: CGFloat = 48
