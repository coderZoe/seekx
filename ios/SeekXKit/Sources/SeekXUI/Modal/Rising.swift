import SwiftUI

extension Animation {
    /// 从底部升起的一层（多选时的底栏这类）进出用的动画：约 0.3 秒，开头快结尾慢慢停住，和左滑、下拉回弹一样；那一层自己用 `.transition(.move(edge: .bottom))`
    public static let rising = Animation.spring(response: 0.3, dampingFraction: 1)
}
