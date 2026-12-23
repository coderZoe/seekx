import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let replyPreviewLines = 3
private let cardRadius: CGFloat = 12

/// 展开的回复列表，点一条跳到那层；hasMoreAfter 时后面的页里可能还有，onFindMore 往后取
struct ReplyList: View {
    let entries: [ReplyEntry]
    let folded: Set<Int>
    let hasMoreAfter: Bool
    let context: ContentContext
    let onFindMore: () -> Void
    let onCollapse: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5).fill(Theme.primary).frame(width: 3, height: 14)
                Text(verbatim: "\(entries.count) 条回复").textStyle(.labelLarge)
            }
            ForEach(entries, id: \.comment.floor) { entry in
                let floor = entry.comment.floor
                if folded.contains(floor) {
                    FoldedReplyCard(floor: floor) { context.openFloor(floor) }
                } else {
                    ReplyCard(entry: entry, context: context) { context.openFloor(floor) }
                }
            }
            if hasMoreAfter {
                PlainTextButton("后面的页里可能还有回复，继续查找", action: onFindMore).frame(maxWidth: .infinity)
            }
            PlainTextButton("收起回复", action: onCollapse).frame(maxWidth: .infinity)
        }
        .padding(.bottom, 8)
    }
}

private struct ReplyCard: View {
    let entry: ReplyEntry
    let context: ContentContext
    let onOpen: () -> Void

    var body: some View {
        let user = entry.comment.author.user
        Button(action: onOpen) {
            HStack(alignment: .top, spacing: 10) {
                UserButton(uid: user.uid, name: user.name, open: context.openUser) {
                    Avatar(uid: user.uid, size: 28)
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        HStack(spacing: 6) {
                            Text(nameOrUid(user.name, user.uid)).textStyle(.labelLarge).lineLimit(1)
                            MetaText(entry.kind == .quote ? "引用了这层" : "回复了这层").fixedSize()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        MetaText("#\(entry.comment.floor)").fixedSize()
                    }
                    if !entry.preview.isEmpty {
                        RichText(entry.preview, style: .compactBody, context: context, maxLines: replyPreviewLines, selectable: false)
                            .environment(\.contentTextColor, Theme.onSurfaceVariant)
                    }
                    if !entry.alsoFloors.isEmpty {
                        MetaText("同时回复了 " + entry.alsoFloors.map { "#\($0)" }.joined(separator: "、"))
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .replyCardBox()
    }
}

extension View {
    /// 回复小卡的外观：浅色的底、细边、圆角
    func replyCardBox() -> some View {
        background(Theme.softFill)
            .clipShape(RoundedRectangle(cornerRadius: cardRadius))
            .overlay(RoundedRectangle(cornerRadius: cardRadius).strokeBorder(Theme.hairline, lineWidth: 1))
    }
}
