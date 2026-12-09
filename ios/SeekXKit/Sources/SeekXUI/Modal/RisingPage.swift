import SwiftUI

extension View {
    /// item 不为 nil 时盖上铺满屏幕的一页（发帖、编辑主楼），出现和收起都用 `Animation.rising`；
    /// 页面自己按 `ModalPresentation.isShown` 从底下升起、落下去（`.transition(.move(edge: .bottom))`），关掉时 item 改回 nil
    public func risingPage<Item, Content: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        let shown = Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
        return modal(isPresented: shown, enter: .rising, exit: .rising) {
            if let value = item.wrappedValue {
                content(value)
            }
        }
    }
}
