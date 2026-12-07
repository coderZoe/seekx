import SwiftUI

/// 分组列表、底部面板这类内容在横屏和平板上最宽这么多，居中放，行不会被拉得很散
public let pageMaxWidth: CGFloat = 640

extension View {
    /// 占满宽度，但不超过 `pageMaxWidth`，由外面居中
    public func pageWidth() -> some View {
        frame(maxWidth: pageMaxWidth)
    }
}
