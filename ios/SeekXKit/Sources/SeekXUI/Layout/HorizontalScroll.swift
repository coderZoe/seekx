import SwiftUI

/// 横着滚的一条，不显示滚动条：内容放得下时不能滚、拉不动，放不下时左右滚。
/// iOS 16.4 起由系统按内容大小决定；更早的系统量出内容和露出来的宽度，放得下时停用滚动
public struct HorizontalScroll<Content: View>: View {
    private let content: Content
    @State private var contentWidth: CGFloat = 0
    @State private var visibleWidth: CGFloat = 0

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        if #available(iOS 16.4, *) {
            ScrollView(.horizontal) { content }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        } else {
            ScrollView(.horizontal) {
                content.onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { contentWidth = $0 }
            }
            .scrollIndicators(.hidden)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { visibleWidth = $0 }
            .scrollDisabled(contentWidth <= visibleWidth + fitTolerance)
        }
    }
}

/// 内容比露出来的只宽不到半个点时算放得下：量出来的宽度有零头
let fitTolerance: CGFloat = 0.5
