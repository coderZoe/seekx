import SwiftUI
import WebKit

/// 把已经建好的网页放进界面。同一个网页会在几处之间搬（验证页平时挂在最底下，要用户点时挪进卡片），
/// 每处各有一个容器，网页搬进来时从原来那处挪走；拆掉一处时网页已经搬走了就不动它
struct WebPage: UIViewRepresentable {
    let view: WKWebView

    func makeUIView(context: Context) -> UIView {
        UIView()
    }

    func updateUIView(_ container: UIView, context: Context) {
        guard view.superview !== container else { return }
        view.frame = container.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(view)
    }

    static func dismantleUIView(_ container: UIView, coordinator: ()) {
        for subview in container.subviews { subview.removeFromSuperview() }
    }
}
