import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 面板标题栏的高度，比页面的顶栏矮
let panelBarHeight: CGFloat = 44
private let sendButtonSize: CGFloat = 36

/// 发送圆钮前面空出的距离
private let sendButtonGap: CGFloat = 10

/// 顶栏上格式图标的大小
private let barIconSize: CGFloat = 20

/// 顶上的短横多大，和它占的那一行多高
private let gripWidth: CGFloat = 32
private let gripThickness: CGFloat = 4
private let gripRow: CGFloat = 12

/// 编辑面板的内容：顶栏、正文（输入或预览）、工具栏和表情面板。stickerArea 是表情面板占的高度（键盘收起时），grip 为 true 时顶上有短横、
/// 顶上这一块按住能拖（onDrag、onDragEnd）；header 不为 nil 时在正文上面、和正文一起上下滚动，accessory 在工具栏上方；canSubmit 为 false 时发送按钮不能点。
/// 帖子的正文能插入投票、收款码和抽奖：顶栏的插入菜单打开盖满整屏的生成页，生成好了回到正文。
/// 窗口矮（横着拿手机）时工具栏排成一条放进顶栏，上传进度写在顶栏下面
struct EditorPanel<Header: View, Accessory: View>: View {
    let session: EditorSession
    let tools: EditorTools
    /// 按账号记着的编辑器选择：格式按钮开没开、表情选的哪一组
    @ObservedObject var choices: EditorChoices
    @ObservedObject var keyboard: KeyboardArea
    @Binding var focused: Bool
    @Binding var previewing: Bool
    let stickerArea: CGFloat
    let grip: Bool
    /// 框里有字才能发送
    let needsText: Bool
    let submitting: Bool
    let onSubmit: () -> Void
    let onClose: () -> Void
    let toasts: ToastState
    let header: Header?
    let accessory: Accessory?
    var onDrag: ((DragGesture.Value) -> Void)?
    var onDragEnd: ((DragGesture.Value) -> Void)?
    @State private var headerHeight: CGFloat = 0
    /// 有 header 时正文和 header 一起滚动的那一块多高
    @State private var textHeight: CGFloat = 0
    @State private var inserting: InsertTool?
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        let short = verticalSizeClass == .compact
        VStack(spacing: 0) {
            top(short: short)
            if short { ImageUploadStatus(uploads: tools.uploads) }
            text
            if let accessory { accessory }
            if !previewing {
                if !short { toolbar }
                if keyboard.stickers {
                    stickers
                }
            }
        }
        .onChange(of: focused) { now in
            // 键盘弹出来了，表情面板让位
            if now { keyboard.stickers = false }
        }
        .risingPage(item: $inserting) { tool in
            tool.page(session, tools: tools) { focused = true }
        }
    }

    /// 打开插入工具的生成页；这次编辑里不能用时说明原因
    private func insert(_ tool: InsertTool) {
        if let reason = tool.unavailableReason(session) {
            toasts.show(.hint(reason))
            return
        }
        keyboard.stickers = false
        inserting = tool
    }

    /// 输入或预览，提示排在它下沿上面；有 header 时一起上下滚动，正文最矮占满 header 下面剩下的地方。
    /// 不放进 GeometryReader：iOS 17 上键盘收起、GeometryReader 变大时，里面的滚动区不跟着重排，预览停在键盘弹着时的位置
    @ViewBuilder
    private var text: some View {
        if let header {
            ScrollView {
                VStack(spacing: 0) {
                    header.onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { headerHeight = $0 }
                    writing(scrolls: false, minHeight: max(textHeight - headerHeight, 0))
                }
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { textHeight = $0 }
            .overlay { ToastHost(toasts) }
        } else {
            writing(scrolls: true, minHeight: 0)
                .overlay { ToastHost(toasts) }
        }
    }

    /// 输入框最矮 minHeight，正文下面空着的地方点了也是在框里打字；预览最矮也是这么高
    @ViewBuilder
    private func writing(scrolls: Bool, minHeight: CGFloat) -> some View {
        if previewing {
            EditorPreview(session: session, scrolls: scrolls)
                .frame(minHeight: minHeight, alignment: .top)
        } else {
            EditorInput(buffer: session.text, placeholder: session.kind.placeholder, postId: session.postId, people: session.people, focused: $focused, scrolls: scrolls, minHeight: minHeight)
        }
    }

    /// 表情按钮：开着时换回键盘，关着时表情面板占键盘的位置；这次编辑不能插表情时为 nil
    private var onStickers: (() -> Void)? {
        session.kind.stickers ? { toggleStickers() } : nil
    }

    private var toolbar: some View {
        MarkdownToolbar(
            buffer: session.text,
            uploads: tools.uploads,
            formatting: choices.formattingShown,
            postSyntax: session.kind.postSyntax,
            stickersOpen: keyboard.stickers,
            onStickers: onStickers,
            choices: choices
        )
    }

    private var stickers: some View {
        let buffer = session.text
        return StickerPanel(group: choices.stickerGroup, onGroup: choices.chooseStickerGroup) { sticker in
            buffer.insert(NodeSeek.stickerSnippet(sticker))
        }
        .frame(height: stickerArea)
    }

    @ViewBuilder
    private func top(short: Bool) -> some View {
        let strip = short && !previewing
            ? MarkdownToolStrip(
                buffer: session.text,
                uploads: tools.uploads,
                formatting: choices.formattingShown,
                postSyntax: session.kind.postSyntax,
                stickersOpen: keyboard.stickers,
                onStickers: onStickers
            )
            : nil
        let bar = VStack(spacing: 0) {
            if grip {
                Capsule().fill(Theme.outlineVariant).frame(width: gripWidth, height: gripThickness).frame(maxWidth: .infinity).frame(height: gripRow)
            }
            PanelBar(
                session: session,
                strip: strip,
                previewing: previewing,
                formattingShown: choices.formattingShown,
                needsText: needsText,
                submitting: submitting,
                uploads: tools.uploads,
                onClose: onClose,
                onPreview: showPreview,
                onToggleFormatting: choices.toggleFormatting,
                onInsert: session.kind.postSyntax ? { insert($0) } : nil,
                onSubmit: onSubmit
            )
        }
        .contentShape(Rectangle())
        if let onDrag, let onDragEnd {
            bar.gesture(DragGesture(coordinateSpace: .global).onChanged(onDrag).onEnded(onDragEnd))
        } else {
            bar
        }
    }

    /// 表情：开着时换回键盘；关着时收起键盘、表情面板占它的位置
    private func toggleStickers() {
        if keyboard.stickers {
            focused = true
        } else {
            keyboard.stickers = true
            focused = false
        }
    }

    private func showPreview(_ show: Bool) {
        previewing = show
        if show {
            keyboard.stickers = false
            focused = false
        } else {
            focused = true
        }
    }
}

/// 面板的顶栏：左边关闭和标题，strip 不为 nil 时（窗口矮）标题后面跟着工具条；右边内容和预览、格式、插入（onInsert 不为 nil 时）、发送。
/// 格式显示或隐藏工具栏里的格式按钮
private struct PanelBar: View {
    let session: EditorSession
    let strip: MarkdownToolStrip?
    let previewing: Bool
    let formattingShown: Bool
    let needsText: Bool
    let submitting: Bool
    let uploads: ImageUploads
    let onClose: () -> Void
    let onPreview: (Bool) -> Void
    let onToggleFormatting: () -> Void
    let onInsert: ((InsertTool) -> Void)?
    let onSubmit: () -> Void

    var body: some View {
        TopBar(centered: false, lined: true, color: Theme.sheetSurface, height: panelBarHeight) {
            HStack(spacing: 8) {
                Text(session.title).textStyle(.titleMedium).lineLimit(1).padding(.leading, 4).layoutPriority(1)
                if let strip { strip }
            }
        } navigation: {
            PlainIconButton("关闭", action: onClose) { Image(icon: .close) }
        } actions: {
            TextTab("内容", selected: !previewing) { onPreview(false) }
            TextTab("预览", selected: previewing) { onPreview(true) }
            PlainIconButton(formattingShown ? "隐藏格式按钮" : "显示格式按钮", action: onToggleFormatting) {
                Image(editor: .formatSize).sized(barIconSize)
            }
            .foregroundStyle(formattingShown ? Theme.primary : Theme.onSurfaceVariant)
            .disabled(previewing)
            if let onInsert {
                InsertMenu(session: session, onInsert: onInsert).disabled(previewing)
            }
            SendButton(session: session, uploads: uploads, needsText: needsText, submitting: submitting, action: onSubmit)
                .padding(.leading, sendButtonGap)
        }
    }
}

/// 发送按钮：needsText 时框里有字才能点，还有图片没传完时不能点。盯着框里的字，打字时面板里只有它跟着变
private struct SendButton: View {
    let session: EditorSession
    let uploads: ImageUploads
    let needsText: Bool
    let submitting: Bool
    let action: () -> Void
    @ObservedObject private var text: EditorBuffer

    init(session: EditorSession, uploads: ImageUploads, needsText: Bool, submitting: Bool, action: @escaping () -> Void) {
        self.session = session
        self.uploads = uploads
        self.needsText = needsText
        self.submitting = submitting
        self.action = action
        text = session.text
    }

    var body: some View {
        CircleIconButton(session.kind.submitIcon, label: session.kind.submitLabel, size: sendButtonSize, busy: submitting, action: action)
            .disabled(needsText && text.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .modifier(DisabledWhileUploading(uploads: uploads))
    }
}

/// 插入工具的菜单：点一项先关菜单再调 onInsert；这次编辑里不能用的工具变淡，点了也调 onInsert，由它说明原因
private struct InsertMenu: View {
    let session: EditorSession
    let onInsert: (InsertTool) -> Void
    @State private var open = false

    var body: some View {
        PlainIconButton("插入", action: { open = true }) {
            Image(editor: .toolbar).sized(barIconSize)
        }
        .foregroundStyle(open ? Theme.primary : Theme.onSurfaceVariant)
        .popupMenu(isPresented: $open) {
            ForEach(InsertTool.allCases) { tool in
                PopupMenuItem(tool.label, icon: tool.icon, unavailable: tool.unavailableReason(session) != nil) { onInsert(tool) }
            }
        }
    }
}

/// 预览这次编辑写的内容：按站点的 Markdown 规则显示，帖子和主页说明各按各的规则，引用本帖楼层的和帖子里一样是卡片，发出去以站点显示为准
private struct EditorPreview: View {
    let session: EditorSession
    /// 自己上下滚动；为 false 时放在外面的滚动里
    let scrolls: Bool
    @ObservedObject private var text: EditorBuffer
    @State private var imageSizes = ImageSizes()
    @State private var blockStates = BlockStates()
    @State private var toasts = ToastState()

    init(session: EditorSession, scrolls: Bool) {
        self.session = session
        self.scrolls = scrolls
        text = session.text
    }

    var body: some View {
        if scrolls {
            ScrollView { content }
        } else {
            content
        }
    }

    private var content: some View {
        let blocks = session.kind.preview(text.text, postId: session.postId)
        return VStack(alignment: .leading, spacing: 0) {
            if blocks.isEmpty {
                MetaText("还没有内容")
            }
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                ContentBlock(block, key: "preview-\(index)", context: context, trimTop: index == 0, trimBottom: index == blocks.count - 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
    }

    private var context: ContentContext {
        ContentContext(
            openFloor: { _ in },
            openPost: { _, _ in },
            openUser: nil,
            openOutside: { _ in },
            openImage: { _, _ in },
            toasts: toasts,
            uids: session.people,
            imageSizes: imageSizes,
            blockStates: blockStates
        )
    }
}
