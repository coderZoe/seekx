import SwiftUI

nonisolated extension EnvironmentValues {
    /// 里面的内容画在主色实心底上，颜色用画在主色底上的那一套（`View.onAccentColors`）
    @Entry var onAccent = false
}

extension View {
    /// on 为 true 时里面的内容画在主色实心底上（自己发的私信气泡）：字、链接、线和浅底都换成配主色底的颜色
    public func onAccentColors(_ on: Bool = true) -> some View {
        environment(\.onAccent, on)
    }
}

/// 跟着浅色深色模式变的一种颜色：按当前那套品牌色（`Tones`）算出来。
/// 能直接当 SwiftUI 的填充和字色用；交给 UIKit 时用 `uiColor`
public struct ThemeColor: ShapeStyle, Sendable {
    let shade: @Sendable (Tones) -> UIColor

    init(_ shade: @escaping @Sendable (Tones) -> UIColor) {
        self.shade = shade
    }

    /// 浅色深色模式一样的固定颜色
    init(fixed: UIColor) {
        self.init { _ in fixed }
    }

    public func resolve(in environment: EnvironmentValues) -> Color {
        Color(uiColor: shade(.of(environment.colorScheme, onAccent: environment.onAccent)))
    }

    /// 在 scheme 这种深浅模式下的固定颜色，onAccent 时是画在主色底上的那一套里的；交给 UIKit 时要和别的值比较是否变了用它
    func uiColor(in scheme: ColorScheme, onAccent: Bool = false) -> UIColor {
        shade(.of(scheme, onAccent: onAccent))
    }

    /// 给 UIKit 用的颜色，跟着所在界面的深浅模式变
    public var uiColor: UIColor {
        let shade = shade
        return UIColor { shade(Tones.of($0)) }
    }

    /// 只收 `Color` 的地方用它，同样跟着深浅模式变
    public var color: Color { Color(uiColor: uiColor) }

    /// 同一种颜色，透明度乘上 alpha
    public func opacity(_ alpha: Double) -> ThemeColor {
        let shade = shade
        return ThemeColor { shade($0).scaledAlpha(alpha) }
    }

    /// 浅色模式用 light，深色模式用 dark
    static func either(light: UIColor, dark: UIColor) -> ThemeColor {
        ThemeColor { $0.isLight ? light : dark }
    }
}

nonisolated extension UIColor {
    /// 透明度乘上 alpha
    func scaledAlpha(_ alpha: CGFloat) -> UIColor {
        var a: CGFloat = 0
        getRed(nil, green: nil, blue: nil, alpha: &a)
        return withAlphaComponent(a * alpha)
    }

    /// 把这个颜色铺在不透明的 base 上得到的颜色
    func composited(over base: UIColor) -> UIColor {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (br, bg, bb): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        getRed(&r, green: &g, blue: &b, alpha: &a)
        base.getRed(&br, green: &bg, blue: &bb, alpha: nil)
        return UIColor(red: r * a + br * (1 - a), green: g * a + bg * (1 - a), blue: b * a + bb * (1 - a), alpha: 1)
    }

    /// 从这个颜色往 other 走 fraction 那么远
    func mixed(with other: UIColor, _ fraction: CGFloat) -> UIColor {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (or, og, ob, oa): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        getRed(&r, green: &g, blue: &b, alpha: &a)
        other.getRed(&or, green: &og, blue: &ob, alpha: &oa)
        func mix(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * fraction }
        return UIColor(red: mix(r, or), green: mix(g, og), blue: mix(b, ob), alpha: mix(a, oa))
    }
}
