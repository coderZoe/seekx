import UIKit

/// app 里的震动，各处按"发生了什么"挑，不自己挑震动的种类；只在这几处震：长按生效、左滑拉过执行线、多选时选中或取消一项。
/// 在事情发生的那一刻调 `play()`
public enum Haptic {
    /// 长按生效了：弹出操作、进入多选
    case longPress
    /// 拖过了松手就会执行的那条线，或者退回线内
    case threshold
    /// 多选时选中或取消了一项
    case selectionChanged

    public func play() {
        switch self {
        case .longPress: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .threshold: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .selectionChanged: UISelectionFeedbackGenerator().selectionChanged()
        }
    }
}
