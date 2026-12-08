import SeekXUI
import SwiftUI

/// 居中的那一行最矮多高，和设置行一样
private let actionRowHeight: CGFloat = 52

/// 卡片里居中的一行字，点了做一件事（切换账号、登录、退出登录）；设置搜索点进来要找它时会闪一下
struct ActionRow: View {
    let text: String
    let color: ThemeColor
    let action: () -> Void

    init(_ text: String, color: ThemeColor, action: @escaping () -> Void) {
        self.text = text
        self.color = color
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(text)
                .textStyle(.bodyLarge)
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, minHeight: actionRowHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .settingFocusTarget(text)
    }
}
