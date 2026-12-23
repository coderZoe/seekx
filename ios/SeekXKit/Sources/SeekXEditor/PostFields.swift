import SeekXCore
import SeekXUI
import SwiftUI

private let chipHeight: CGFloat = 32
private let chipIcon: CGFloat = 16
private let chipArrow: CGFloat = 18

/// 发帖和编辑主楼的标题：正文上面一行没有边框的大字输入框，下面一道细线，键盘上的"下一项"跳到正文（onNext）
struct PostTitleField: View {
    @ObservedObject var text: EditorBuffer
    var focused: FocusState<Bool>.Binding
    let onNext: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            TextField(text: Binding(get: { text.text }, set: { text.setText($0) }), prompt: Text("请输入标题").foregroundColor(Theme.outline.color)) { EmptyView() }
                .textStyle(.headlineSmall)
                .foregroundStyle(Theme.onSurface)
                .tint(Theme.primary)
                .submitLabel(.next)
                .focused(focused)
                .onSubmit(onNext)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 12)
            Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 16)
        }
    }
}

/// 工具栏上方的一排选项胶囊
public struct PostOptionRow<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: 8) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
    }
}

/// 一枚选项胶囊：图标、现在的值、向下的箭头。unset 为 true 时还没选，整枚是主题色，提醒要选
public struct OptionChip: View {
    private let icon: Image
    private let text: String
    private let unset: Bool
    private let action: () -> Void

    public init(icon: Image, text: String, unset: Bool, action: @escaping () -> Void) {
        self.icon = icon
        self.text = text
        self.unset = unset
        self.action = action
    }

    public var body: some View {
        let accent = unset ? Theme.primary : Theme.onSurfaceVariant
        Button(action: action) {
            HStack(spacing: 5) {
                icon.sized(chipIcon).foregroundStyle(accent)
                Text(text).textStyle(.bodyMedium).foregroundStyle(unset ? Theme.primary : Theme.onSurface).lineLimit(1)
                Image(icon: .dropDown).sized(chipArrow).foregroundStyle(accent)
            }
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .frame(minHeight: chipHeight)
            .background(Theme.surface, in: Capsule())
            .overlay { Capsule().strokeBorder(unset ? Theme.primary : Theme.outlineVariant, lineWidth: 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.fade)
    }
}

/// 阅读限制的胶囊，发帖和编辑主楼用：点开是弹出菜单，当前那项打勾；公开时是开着的锁，有限制时是关着的锁
public struct ReadLimitChip: View {
    private let readLimit: ReadLimit?
    private let readLimits: [ReadLimit?]
    private let onReadLimit: (ReadLimit?) -> Void
    @State private var open = false

    public init(readLimit: ReadLimit?, readLimits: [ReadLimit?], onReadLimit: @escaping (ReadLimit?) -> Void) {
        self.readLimit = readLimit
        self.readLimits = readLimits
        self.onReadLimit = onReadLimit
    }

    public var body: some View {
        OptionChip(icon: readLimit == nil ? Image(editor: .lockOpen) : Image(icon: .lock), text: NodeSeek.readLimitText(readLimit), unset: false) { open = true }
            .popupMenu(isPresented: $open) {
                ForEach(Array(readLimits.enumerated()), id: \.offset) { _, limit in
                    PopupMenuItem(NodeSeek.readLimitText(limit), checked: limit == readLimit) { onReadLimit(limit) }
                }
            }
    }
}
