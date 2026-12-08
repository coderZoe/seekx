import SeekXUI
import SwiftUI

/* 列表多选删除共用的几样：浏览历史，以后的 Cloudflare 地址 */

private let pickMark: CGFloat = 22
private let pickMarkBorder: CGFloat = 1.5
private let pickCheck: CGFloat = 16
private let pickBarHeight: CGFloat = 64
private let deleteButtonMinWidth: CGFloat = 112

/// 多选时的圆圈：选中时是实心的主题色圆圈里一个勾，没选中时是空心的
struct PickMark: View {
    let picked: Bool

    var body: some View {
        ZStack {
            if picked {
                Circle().fill(Theme.primary)
                Image(icon: .check).sized(pickCheck).foregroundStyle(Theme.onPrimary)
            } else {
                Circle().strokeBorder(Theme.outline, lineWidth: pickMarkBorder)
            }
        }
        .frame(width: pickMark, height: pickMark)
    }
}

/// 多选时底部的一栏，和页面同一种底色：左边全选，都选上时圆圈是实心的，再点全部取消；右边删除，按钮上写 deleteText，deletable 为 false 时是灰的点不了
struct PickBar: View {
    let all: Bool
    let deleteText: String
    let deletable: Bool
    let onToggleAll: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onToggleAll) {
                HStack(spacing: 10) {
                    PickMark(picked: all)
                    Text("全选").textStyle(.bodyLarge).foregroundStyle(Theme.onSurface)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 8)
                .contentShape(Capsule())
            }
            .buttonStyle(.plainFade)
            .accessibilityAddTraits(all ? .isSelected : [])
            Spacer(minLength: 12)
            CapsuleButton(deleteText, look: .destructive, minWidth: deleteButtonMinWidth, action: onDelete)
                .disabled(!deletable)
        }
        .padding(.horizontal, groupCardMargin)
        .frame(height: pickBarHeight)
        .background(Theme.groupedBackground)
    }
}

extension Set {
    /// 选上或者取消 element
    mutating func toggle(_ element: Element) {
        if remove(element) == nil { insert(element) }
    }
}
