import SwiftUI

/// 内容放得下时按内容的高度，放不下时在给的高度里上下滚动。内容只建一份，里面的输入框、网页不会有两份
public struct FitScroll<Content: View>: View {
    private let content: Content
    @State private var contentHeight: CGFloat = 0

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        ScrollView {
            content.onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: contentHeight)
    }
}
