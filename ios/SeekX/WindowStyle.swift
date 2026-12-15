import SwiftUI
import UIKit

extension View {
    /// 把深浅模式设在这一块所在的整个窗口上，`.unspecified` 时跟着手机：窗口里的页面和在它上面弹出的（盖层、系统分享面板、选图片、网页）都照它画。
    /// 不用 `preferredColorScheme`：iOS 17 上它不传给弹出来的页面
    func windowStyle(_ style: UIUserInterfaceStyle) -> some View {
        background {
            WindowStyle(style: style)
                // 不参与点按判断：iOS 17 的 SwiftUI 会把点在前面按钮上的点按判给垫在后面的 UIKit 视图，按钮就点不动
                .allowsHitTesting(false)
        }
    }
}

private struct WindowStyle: UIViewRepresentable {
    let style: UIUserInterfaceStyle

    func makeUIView(context: Context) -> WindowStyleView {
        WindowStyleView()
    }

    func updateUIView(_ view: WindowStyleView, context: Context) {
        view.style = style
    }
}

/// 看不见的一块：放进窗口时、要设的深浅模式变了时，把它设到所在的窗口上
private final class WindowStyleView: UIView {
    var style = UIUserInterfaceStyle.unspecified {
        didSet { apply() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        apply()
    }

    private func apply() {
        window?.overrideUserInterfaceStyle = style
    }
}
