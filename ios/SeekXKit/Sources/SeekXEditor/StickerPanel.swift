import SeekXCore
import SeekXUI
import SwiftUI

private let stickerCell: CGFloat = 56
private let stickerInset: CGFloat = 6

/// 表情面板，占着键盘的位置：上面是表情，下面按组切换；显示名字是 group 的那一组，切组时调 onGroup，group 为 nil 或没有这一组时显示第一组。
/// 底色铺到屏幕底边
struct StickerPanel: View {
    let group: String?
    let onGroup: (String) -> Void
    let onPick: (EditorSticker) -> Void

    var body: some View {
        let groups = NodeSeek.stickerGroups
        let selected = groups.firstIndex { $0.name == group } ?? 0
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: stickerCell), spacing: 0)], spacing: 0) {
                    ForEach(groups[selected].stickers, id: \.code) { sticker in
                        Button { onPick(sticker) } label: {
                            StickerImage(url: sticker.url)
                                .aspectRatio(1, contentMode: .fit)
                                .padding(stickerInset)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plainFade)
                        .accessibilityLabel(sticker.code)
                    }
                }
                .padding(8)
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(groups, id: \.name) { item in
                        TextTab(item.name, selected: item.name == groups[selected].name) { onGroup(item.name) }
                    }
                }
                .padding(.horizontal, 8)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
        .background(Theme.surfaceContainerLow, ignoresSafeAreaEdges: .bottom)
    }
}

/// 一个表情：整个放进给的格子里，动图会动；取到之前什么都不画
private struct StickerImage: View {
    let url: String
    @Environment(\.siteImage) private var load
    @State private var picture: LoadedImage?

    var body: some View {
        Color.clear
            .overlay {
                if let picture { LoadedImageView(picture, contentMode: .scaleAspectFit) }
            }
            .task(id: url) { picture = await load(url, nil) }
    }
}

/// 一排里的文字标签：选中的用正文颜色加粗，没选中的淡一些，按下时变淡
struct TextTab: View {
    let label: String
    let selected: Bool
    let action: () -> Void

    init(_ label: String, selected: Bool, action: @escaping () -> Void) {
        self.label = label
        self.selected = selected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(label)
                .textStyle(.labelLarge)
                .fontWeight(selected ? .semibold : .regular)
                .foregroundStyle(selected ? Theme.onSurface : Theme.unselected)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plainFade)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
