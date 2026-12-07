import SwiftUI

extension View {
    /// 浮起来的阴影：height 是浮起多高，和 Android 的高度同一个数，越高阴影越大越散
    public func elevation(_ height: CGFloat) -> some View {
        shadow(color: .black.opacity(0.14), radius: height * 0.6, y: height * 0.35)
    }
}
