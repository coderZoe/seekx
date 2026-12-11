import SwiftUI

/// 内容放得下时按内容的高度，不能滚、拉不动；放不下时在给的高度里上下滚动。内容只建一份，里面的输入框、网页不会有两份。
/// iOS 16.4 起由系统按内容大小决定能不能拉；更早的系统比较内容和露出来的高度，放得下时停用滚动
public struct FitScroll<Content: View>: View {
    private let content: Content
    @State private var contentHeight: CGFloat = 0
    @State private var visibleHeight: CGFloat = 0

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        if #available(iOS 16.4, *) {
            scroll.scrollBounceBehavior(.basedOnSize)
        } else {
            scroll
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { visibleHeight = $0 }
                .scrollDisabled(contentHeight <= visibleHeight + fitTolerance)
        }
    }

    private var scroll: some View {
        ScrollView {
            content.onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { contentHeight = $0 }
        }
        .frame(maxHeight: contentHeight)
    }
}
