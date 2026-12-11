import SeekXCore
import SeekXUI
import SwiftUI

private let drawerWidth: CGFloat = 280
private let rowRadius: CGFloat = 12
private let rowHeight: CGFloat = 48
private let iconSize: CGFloat = 22

/// 分区的图标，和网页侧边栏一样。站点新增了这里没有的分区时不显示图标
private let icons: [String: String] = [
    "daily": "categoryDaily",
    "tech": "categoryTech",
    "info": "categoryInfo",
    "review": "categoryReview",
    "trade": "categoryTrade",
    "carpool": "categoryCarpool",
    "promotion": "categoryPromotion",
    "life": "categoryLife",
    "dev": "categoryDev",
    "photo-share": "categoryPhotoShare",
    "expose": "categoryExpose",
    "inside": "categoryInside",
    "meaningless": "categoryMeaningless",
    "sandbox": "categorySandbox",
]

/// 分区抽屉，照苹果 iPad 上邮件、备忘录的侧边栏：每个分区一行，当前的分区铺一层淡主色、字和图标变主色；放在 `.modal` 里，选了一个就收起
struct CategoryDrawer: View {
    let categories: [SeekXCore.Category]
    let selected: SeekXCore.Category?
    let onSelect: (SeekXCore.Category?) -> Void
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        SidePanel(width: drawerWidth) {
            row("全部", icon: "categoryAll", selected: selected == nil) { onSelect(nil) }
            ForEach(categories, id: \.key) { category in
                row(category.name, icon: icons[category.key], selected: selected?.key == category.key) { onSelect(category) }
            }
        }
    }

    private func row(_ name: String, icon: String?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            modal.dismiss()
        } label: {
            HStack(spacing: 16) {
                Group {
                    if let icon {
                        Image(decorative: icon, bundle: .module).resizable().scaledToFit()
                    } else {
                        Color.clear
                    }
                }
                .frame(width: iconSize, height: iconSize)
                .foregroundStyle(selected ? Theme.primary : Theme.onSurfaceVariant)
                Text(name)
                    .textStyle(.bodyLarge)
                    .fontWeight(selected ? .semibold : .regular)
                    .foregroundStyle(selected ? Theme.primary : Theme.onSurface)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
            .background(selected ? Theme.selectedRow : Theme.drawerSurface)
            .clipShape(RoundedRectangle(cornerRadius: rowRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
