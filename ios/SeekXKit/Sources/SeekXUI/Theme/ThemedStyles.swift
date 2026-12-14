import SwiftUI

/* 品牌色（`ThemeColor`）的上色修饰器，和 SwiftUI 的同名：按所在环境的深浅模式、是不是画在主色底上算成 Color 再交给 SwiftUI */

extension View {
    /// 字色和图标的颜色
    public func foregroundStyle(_ color: ThemeColor) -> some View {
        ThemeResolved(color) { self.foregroundStyle($0) }
    }

    /// 铺满后面的底色
    public func background(_ color: ThemeColor, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View {
        ThemeResolved(color) { self.background($0, ignoresSafeAreaEdges: edges) }
    }

    /// 选中、光标这类强调色
    public func tint(_ color: ThemeColor) -> some View {
        ThemeResolved(color) { self.tint($0) }
    }

    /// 按 shape 的形状铺在后面的底色
    public func background<S: Shape>(_ color: ThemeColor, in shape: S, fillStyle: FillStyle = FillStyle()) -> some View {
        ThemeResolved(color) { self.background($0, in: shape, fillStyle: fillStyle) }
    }
}

extension Shape {
    public func fill(_ color: ThemeColor, style: FillStyle = FillStyle()) -> some View {
        ThemeResolved(color) { self.fill($0, style: style) }
    }

    public func stroke(_ color: ThemeColor, lineWidth: CGFloat = 1) -> some View {
        ThemeResolved(color) { self.stroke($0, lineWidth: lineWidth) }
    }

    public func stroke(_ color: ThemeColor, style: StrokeStyle) -> some View {
        ThemeResolved(color) { self.stroke($0, style: style) }
    }
}

extension InsettableShape {
    public func strokeBorder(_ color: ThemeColor, lineWidth: CGFloat = 1) -> some View {
        ThemeResolved(color) { self.strokeBorder($0, lineWidth: lineWidth) }
    }

    public func strokeBorder(_ color: ThemeColor, style: StrokeStyle) -> some View {
        ThemeResolved(color) { self.strokeBorder($0, style: style) }
    }
}

/// 读出所在环境的深浅模式和是不是画在主色底上，把品牌色算成 Color 交给 content
private struct ThemeResolved<Content: View>: View {
    let color: ThemeColor
    let content: (Color) -> Content
    @Environment(\.colorScheme) private var scheme
    @Environment(\.onAccent) private var onAccent

    init(_ color: ThemeColor, @ViewBuilder content: @escaping (Color) -> Content) {
        self.color = color
        self.content = content
    }

    var body: some View {
        content(Color(uiColor: color.uiColor(in: scheme, onAccent: onAccent)))
    }
}
