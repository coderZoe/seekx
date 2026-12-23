import SeekXData
import SeekXUI
import SwiftUI

/// 折着的楼层写什么：不写名字，屏蔽本来就是不想看到这个人
private func foldedText(_ floor: Int) -> String { "已屏蔽的回复 · #\(floor)" }

/// 屏蔽的人的楼层选了折叠时代替整层的一行：左边"已屏蔽的回复 · #N"，右边"点开看"或"收起"，整行能点
struct FoldedFloor: View {
    let floor: Int
    let open: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 8) {
                Image(icon: .block).sized(18).foregroundStyle(Theme.outline)
                Text(foldedText(floor))
                    .textStyle(.bodyMedium)
                    .foregroundStyle(Theme.outline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(open ? "收起" : "点开看").textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant)
                Image(icon: .arrowRight)
                    .sized(20)
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .rotationEffect(.degrees(open ? -90 : 90))
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
    }
}

/// 楼层下面回复列表里屏蔽的人的那一条：和别的回复一样的小卡，只写"已屏蔽的回复 · #N"，点了跳到那一层
struct FoldedReplyCard: View {
    let floor: Int
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 8) {
                Image(icon: .block).sized(16).foregroundStyle(Theme.outline)
                Text(foldedText(floor)).textStyle(.bodyMedium).foregroundStyle(Theme.outline)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .replyCardBox()
    }
}
