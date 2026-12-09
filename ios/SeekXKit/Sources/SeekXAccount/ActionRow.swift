import SeekXUI
import SwiftUI

/// 居中的那一行最矮多高，和设置行一样
private let actionRowHeight: CGFloat = 52

/// 卡片里居中的一行字，点了做一件事（切换账号、登录、退出登录、测试连接）；enabled 为 false 时字是灰的、点不了。设置搜索点进来要找它时会闪一下
struct ActionRow: View {
    let text: String
    let color: ThemeColor
    let enabled: Bool
    let action: () -> Void

    init(_ text: String, color: ThemeColor, enabled: Bool = true, action: @escaping () -> Void) {
        self.text = text
        self.color = color
        self.enabled = enabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(text)
                .textStyle(.bodyLarge)
                .foregroundStyle(enabled ? color : Theme.outline)
                .frame(maxWidth: .infinity, minHeight: actionRowHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .disabled(!enabled)
        .settingFocusTarget(text)
    }
}
