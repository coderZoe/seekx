import Combine
import SwiftUI
import UIKit

/// 编辑器底部的键盘区：系统键盘或表情面板。表情面板和弹出过的键盘一样高，键盘还没弹出过、或者只是外接键盘时屏幕上的那一条时，用默认的高度
final class KeyboardArea: ObservableObject {
    /// 表情面板开着
    @Published var stickers = false

    /// 键盘弹出过的高度（从屏幕底边算），还没弹出过时是 0
    @Published private(set) var keyboardHeight: CGFloat = 0

    private var watcher: NSObjectProtocol?

    init() {
        watcher = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { [weak self] note in
            let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
            MainActor.assumeIsolated {
                if let height = frame?.height, height >= minKeyboardHeight { self?.keyboardHeight = height }
            }
        }
    }

    isolated deinit {
        watcher.map(NotificationCenter.default.removeObserver)
    }

    /// 表情面板的高度（从屏幕底边算）
    var panelHeight: CGFloat { keyboardHeight > 0 ? keyboardHeight : defaultStickerPanelHeight }
}
