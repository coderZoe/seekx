import UIKit

/// 剪贴板
public enum Clipboard {
    /// 复制文字，再在 toasts 里提示一条"已复制"：iOS 复制时什么都不显示，由 app 自己告诉一声
    public static func copy(_ text: String, toasts: ToastState) {
        UIPasteboard.general.string = text
        toasts.show(.done(copied))
    }

    /// 复制后提示的话
    static let copied = "已复制"
}
