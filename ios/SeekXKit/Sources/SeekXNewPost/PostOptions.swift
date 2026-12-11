import SeekXCore
import SeekXEditor
import SeekXUI
import SwiftUI

/// 板块面板里一行几个，13 个板块排四行
private let categoryColumns = 4
private let cellHeight: CGFloat = 40
private let cellCorner: CGFloat = 12
private let cellGap: CGFloat = 8
private let noticeCorner: CGFloat = 12

/// 工具栏上方的两枚胶囊：板块、阅读限制；没选板块时那一枚是主题色的"选择板块"
struct PostOptions: View {
    let category: SeekXCore.Category?
    let readLimit: ReadLimit?
    let readLimits: [ReadLimit?]
    let onPickCategory: () -> Void
    let onReadLimit: (ReadLimit?) -> Void

    var body: some View {
        PostOptionRow {
            OptionChip(icon: Image("category", bundle: .module), text: category?.name ?? "选择板块", unset: category == nil, action: onPickCategory)
            ReadLimitChip(readLimit: readLimit, readLimits: readLimits, onReadLimit: onReadLimit)
        }
    }
}

/// 选板块：从底部升起的面板，板块四个一行，选中的那格是主题色，点一格就选好、面板收起；下面是网页发帖页的"重要提醒"原文；
/// 还不知道有哪些板块时转圈
struct CategoryPanel: View {
    let categories: [SeekXCore.Category]
    let selected: String?
    let onPick: (SeekXCore.Category) -> Void
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        BottomPanel {
            VStack(spacing: 0) {
                ZStack {
                    Text("板块").textStyle(.titleMedium).foregroundStyle(Theme.onSurface)
                    HStack {
                        Spacer(minLength: 0)
                        PlainIconButton("关闭", action: { modal.dismiss() }) {
                            Image(icon: .close).sized(20).foregroundStyle(Theme.onSurfaceVariant)
                        }
                    }
                }
                .padding(.bottom, 16)
                if categories.isEmpty {
                    ArcSpinner(size: 24, color: Theme.primary.color)
                        .frame(maxWidth: .infinity)
                        .frame(height: cellHeight * 2)
                }
                Grid(horizontalSpacing: cellGap, verticalSpacing: cellGap) {
                    ForEach(rows, id: \.first?.key) { row in
                        GridRow {
                            ForEach(row, id: \.key) { category in
                                CategoryCell(name: category.name, selected: category.key == selected) {
                                    onPick(category)
                                    modal.dismiss()
                                }
                            }
                            ForEach(row.count..<categoryColumns, id: \.self) { _ in
                                Color.clear.frame(height: 0)
                            }
                        }
                    }
                }
                PostingNoticeCard(notice: NodeSeek.postingNotice)
                    .padding(.top, 16)
            }
        }
    }

    /// 板块按一行 `categoryColumns` 个分好
    private var rows: [[SeekXCore.Category]] {
        stride(from: 0, to: categories.count, by: categoryColumns).map { Array(categories[$0..<min($0 + categoryColumns, categories.count)]) }
    }
}

/// 面板里的一格板块：选中的那格是主题色的底和边
private struct CategoryCell: View {
    let name: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cellCorner)
        Button(action: action) {
            Text(name)
                .textStyle(selected ? .titleSmall : .bodyMedium)
                .foregroundStyle(selected ? Theme.onPrimaryContainer : Theme.onSurface)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 4)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: cellHeight)
                .background(selected ? Theme.primaryContainer : Theme.fill, in: shape)
                .overlay { if selected { shape.strokeBorder(Theme.primary, lineWidth: 1.5) } }
                .contentShape(shape)
        }
        .buttonStyle(.fade)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 网页发帖页的"重要提醒"：标题前一个警告图标，几条规则一条一行，最后一句单独一行
private struct PostingNoticeCard: View {
    let notice: PostingNotice

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(icon: .warning).sized(16)
                Text(notice.title).textStyle(.labelLarge)
            }
            ForEach(notice.rules, id: \.self) { rule in
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(verbatim: "•").textStyle(.bodySmall).padding(.leading, 4).padding(.trailing, 6)
                    Text(rule).textStyle(.bodySmall)
                }
            }
            Text(notice.closing).textStyle(.bodySmall)
        }
        .foregroundStyle(Theme.onCautionTile)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.cautionTile, in: RoundedRectangle(cornerRadius: noticeCorner))
    }
}
