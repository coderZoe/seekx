import SwiftUI

/// 点了打开这个人的头像、名字，连同自己的位置和形状（shape）交出去，用户卡片挨着它弹出；open 为 nil 时只是显示
public struct UserButton<Label: View>: View {
    private let uid: Int?
    private let name: String?
    private let shape: AnchorShape
    private let open: OpenUser?
    private let label: Label
    @State private var place = WindowPlace()

    public init(uid: Int?, name: String?, shape: AnchorShape = .circle, open: OpenUser?, @ViewBuilder label: () -> Label) {
        self.uid = uid
        self.name = name
        self.shape = shape
        self.open = open
        self.label = label()
    }

    public var body: some View {
        if let open {
            Button { open(uid, name, CardAnchor(frame: place.frame, shape: shape)) } label: { label }
                .buttonStyle(.plainFade)
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { place.frame = $0 }
                .accessibilityLabel(nameOrUid(name, uid))
        } else {
            label
        }
    }
}

/// 一块在窗口里的位置：只在点的时候读，滚动时记下来也不重画
private final class WindowPlace {
    var frame = CGRect.zero
}
