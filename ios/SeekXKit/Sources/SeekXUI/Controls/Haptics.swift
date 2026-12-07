import SwiftUI

/// app 里的震动，各处按"发生了什么"挑，不自己挑震动的种类；只在这几处震：长按生效、左滑拉过执行线、多选时选中或取消一项
public enum Haptic {
    /// 长按生效了：弹出操作、进入多选
    public static let longPress = SensoryFeedback.impact(weight: .medium)

    /// 拖过了松手就会执行的那条线，或者退回线内
    public static let threshold = SensoryFeedback.impact(weight: .light)

    /// 多选时选中或取消了一项
    public static let selectionChanged = SensoryFeedback.selection
}
