import PhotosUI
import SeekXCore
import SeekXUI
import SwiftUI

private let columns = 9
private let iconSize: CGFloat = 20
private let buttonSize: CGFloat = 40

/// 工具栏上一个按钮：menu 不为 nil 时点了在按钮旁弹出这个菜单
struct EditorTool {
    let icon: Image
    let label: String
    var enabled = true
    var active = false
    var menu: ToolMenu?
    var action: () -> Void = {}
}

/// 工具栏按钮弹出的菜单
enum ToolMenu {
    /// 提示块：五种类型，下面一组是折叠方式
    case alert
    /// 折叠块和标签页
    case fold
}

/// Markdown 工具栏，放在键盘上方，按钮和网页编辑器一样，每行 9 格，第一行最后一格展开其余的行：formatting 为 false 时只留表情、图片；
/// onStickers 为 nil 时没有表情按钮；postSyntax 为 true 时多提示块和折叠；expanded 是展开了其余的行。上传进度写在按钮上面
public struct MarkdownToolbar: View {
    let buffer: EditorBuffer
    let uploads: ImageUploads
    let formatting: Bool
    let postSyntax: Bool
    let stickersOpen: Bool
    let onStickers: (() -> Void)?
    let expanded: Bool
    let onToggleExpanded: () -> Void

    init(
        buffer: EditorBuffer,
        uploads: ImageUploads,
        formatting: Bool,
        postSyntax: Bool,
        stickersOpen: Bool,
        onStickers: (() -> Void)?,
        expanded: Bool,
        onToggleExpanded: @escaping () -> Void
    ) {
        self.buffer = buffer
        self.uploads = uploads
        self.formatting = formatting
        self.postSyntax = postSyntax
        self.stickersOpen = stickersOpen
        self.onStickers = onStickers
        self.expanded = expanded
        self.onToggleExpanded = onToggleExpanded
    }

    /// 私信输入条上方的工具：图片和格式按钮，没有表情和帖子才有的提示块、折叠；展开其余的行按账号记着
    public init(buffer: EditorBuffer, tools: EditorTools) {
        let choices = tools.choices
        self.init(
            buffer: buffer,
            uploads: tools.uploads,
            formatting: true,
            postSyntax: false,
            stickersOpen: false,
            onStickers: nil,
            expanded: choices.toolbarExpanded,
            onToggleExpanded: choices.toggleToolbar
        )
    }

    public var body: some View {
        MarkdownTools(buffer: buffer, uploads: uploads, postSyntax: postSyntax, stickersOpen: stickersOpen, onStickers: onStickers) { inserts, formats, alertFold in
            VStack(spacing: 0) {
                Rectangle().fill(Theme.hairline).frame(height: 1)
                ImageUploadStatus(uploads: uploads)
                if formatting {
                    let tools = inserts + formats
                    ToolRow(tools: Array(tools.prefix(columns - 1)), buffer: buffer, alertFold: alertFold) {
                        PlainIconButton(expanded ? "收起更多工具" : "更多工具", action: onToggleExpanded) {
                            Image(editor: .expandMore).sized(iconSize).rotationEffect(.degrees(expanded ? 180 : 0))
                        }
                        .foregroundStyle(Theme.onSurfaceVariant)
                    }
                    if expanded {
                        let rest = Array(tools.dropFirst(columns - 1))
                        ForEach(Array(stride(from: 0, to: rest.count, by: columns)), id: \.self) { start in
                            ToolRow(tools: Array(rest[start..<min(start + columns, rest.count)]), buffer: buffer, alertFold: alertFold) { EmptyView() }
                        }
                    }
                } else {
                    ToolRow(tools: inserts, buffer: buffer, alertFold: alertFold) { EmptyView() }
                }
            }
            .padding(.horizontal, 4)
            .background(Theme.sheetToolbar)
        }
    }
}

/// 排成一条的 Markdown 工具，窗口矮（横着拿手机）时放进顶栏：按钮和 `MarkdownToolbar` 一样，放不下时左右滑动；上传进度由页面放一个 `ImageUploadStatus` 显示
public struct MarkdownToolStrip: View {
    let buffer: EditorBuffer
    let uploads: ImageUploads
    let formatting: Bool
    let postSyntax: Bool
    let stickersOpen: Bool
    let onStickers: (() -> Void)?

    init(buffer: EditorBuffer, uploads: ImageUploads, formatting: Bool, postSyntax: Bool, stickersOpen: Bool, onStickers: (() -> Void)?) {
        self.buffer = buffer
        self.uploads = uploads
        self.formatting = formatting
        self.postSyntax = postSyntax
        self.stickersOpen = stickersOpen
        self.onStickers = onStickers
    }

    /// 私信顶栏里的工具：图片和格式按钮
    public init(buffer: EditorBuffer, tools: EditorTools) {
        self.init(buffer: buffer, uploads: tools.uploads, formatting: true, postSyntax: false, stickersOpen: false, onStickers: nil)
    }

    public var body: some View {
        MarkdownTools(buffer: buffer, uploads: uploads, postSyntax: postSyntax, stickersOpen: stickersOpen, onStickers: onStickers) { inserts, formats, alertFold in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(Array((formatting ? inserts + formats : inserts).enumerated()), id: \.offset) { _, tool in
                        ToolButton(tool: tool, buffer: buffer, alertFold: alertFold)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
    }
}

/// 工具栏和工具条共用的按钮和对话框：inserts 是表情、图片，formats 是格式按钮；图片按钮从系统相册选图上传（最多 `maxImages` 张），
/// 当前账号还没授权图床时先确认授权；清空先确认；postSyntax 时最后多提示块和折叠
private struct MarkdownTools<Content: View>: View {
    let buffer: EditorBuffer
    let uploads: ImageUploads
    let postSyntax: Bool
    let stickersOpen: Bool
    let onStickers: (() -> Void)?
    @ViewBuilder let content: (_ inserts: [EditorTool], _ formats: [EditorTool], _ alertFold: Binding<AlertFold>) -> Content
    @State private var confirmingClear = false
    @State private var alertFold = AlertFold.fixed
    @State private var askingAuthorization = false
    @State private var picking = false
    @State private var picked: [PhotosPickerItem] = []

    var body: some View {
        content(insertTools, formatTools, $alertFold)
            .modal(isPresented: $confirmingClear) {
                ActionPanel(title: "清空输入框里的全部内容？", actions: [DialogAction("清空", destructive: true, action: buffer.clear)])
            }
            .modal(isPresented: $askingAuthorization) {
                ImageAuthDialog(auth: uploads.authorization) { picking = true }
            }
            .photosPicker(isPresented: $picking, selection: $picked, maxSelectionCount: maxImages, selectionBehavior: .ordered, matching: .images)
            .onChange(of: picked) { _, items in
                guard !items.isEmpty else { return }
                uploads.upload(items, into: buffer)
                picked = []
            }
    }

    private var insertTools: [EditorTool] {
        let image = EditorTool(icon: Image(editor: .formatImage), label: "图片") {
            if uploads.authorization.authorized { picking = true } else { askingAuthorization = true }
        }
        guard let onStickers else { return [image] }
        return [EditorTool(icon: Image(editor: .sticker), label: "表情", active: stickersOpen, action: onStickers), image]
    }

    private var formatTools: [EditorTool] {
        let buffer = buffer
        var tools = [
            EditorTool(icon: Image(editor: .formatBold), label: "加粗") { buffer.apply(.bold) },
            EditorTool(icon: Image(editor: .formatItalic), label: "斜体") { buffer.apply(.italic) },
            EditorTool(icon: Image(editor: .formatHeading), label: "标题") { buffer.apply(.heading) },
            EditorTool(icon: Image(editor: .formatLink), label: "链接") { buffer.apply(.link) },
            EditorTool(icon: Image(editor: .formatQuote), label: "引用") { buffer.apply(.quote) },
            EditorTool(icon: Image(editor: .formatCode), label: "代码块") { buffer.apply(.code) },
            EditorTool(icon: Image(editor: .formatStrike), label: "删除线") { buffer.apply(.strike) },
            EditorTool(icon: Image(editor: .formatBullets), label: "无序列表") { buffer.apply(.bullets) },
            EditorTool(icon: Image(editor: .formatNumbers), label: "有序列表") { buffer.apply(.numbers) },
            EditorTool(icon: Image(editor: .formatTable), label: "表格") { buffer.apply(.table) },
            EditorTool(icon: Image(editor: .formatDivider), label: "分割线") { buffer.apply(.divider) },
            EditorTool(icon: Image(editor: .undo), label: "撤销", enabled: buffer.canUndo, action: buffer.undo),
            EditorTool(icon: Image(editor: .redo), label: "重做", enabled: buffer.canRedo, action: buffer.redo),
            EditorTool(icon: Image(editor: .clear), label: "清空") { confirmingClear = true },
        ]
        if postSyntax {
            tools.append(EditorTool(icon: Image(editor: .formatAlert), label: "提示块", menu: .alert))
            tools.append(EditorTool(icon: Image(editor: .formatFold), label: "折叠块和标签页", menu: .fold))
        }
        return tools
    }
}

/// 一行 9 格，按钮从左往右放，trailing 占最后一格，各行的按钮上下对齐
private struct ToolRow<Trailing: View>: View {
    let tools: [EditorTool]
    let buffer: EditorBuffer
    @Binding var alertFold: AlertFold
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        let hasTrailing = Trailing.self != EmptyView.self
        HStack(spacing: 0) {
            ForEach(Array(tools.enumerated()), id: \.offset) { _, tool in
                ToolButton(tool: tool, buffer: buffer, alertFold: $alertFold).frame(maxWidth: .infinity)
            }
            ForEach(0..<max(columns - tools.count - (hasTrailing ? 1 : 0), 0), id: \.self) { _ in
                Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
            }
            if hasTrailing {
                trailing().frame(maxWidth: .infinity)
            }
        }
    }
}

/// 签名这种只显示成一行的地方用的格式工具，排成一条：加粗、斜体、删除线、链接、私信、行内代码、撤销、重做，没有图片、引用、标题这些一行里用不上的。
/// chatTo 不为 nil 时有"私信"，插入和这个人私信的链接，签名里写自己的
public struct InlineToolStrip: View {
    private let buffer: EditorBuffer
    private let chatTo: Int?

    public init(buffer: EditorBuffer, chatTo: Int?) {
        self.buffer = buffer
        self.chatTo = chatTo
    }

    public var body: some View {
        let buffer = buffer
        var tools = [
            EditorTool(icon: Image(editor: .formatBold), label: "加粗") { buffer.apply(.bold) },
            EditorTool(icon: Image(editor: .formatItalic), label: "斜体") { buffer.apply(.italic) },
            EditorTool(icon: Image(editor: .formatStrike), label: "删除线") { buffer.apply(.strike) },
            EditorTool(icon: Image(editor: .formatLink), label: "链接") { buffer.apply(.link) },
        ]
        if let chatTo {
            tools.append(EditorTool(icon: Image(editor: .formatMessage), label: "私信") { buffer.insert(NodeSeek.chatLinkMarkdown(chatTo)) })
        }
        tools += [
            EditorTool(icon: Image(editor: .formatCode), label: "代码") { buffer.apply(.inlineCode) },
            EditorTool(icon: Image(editor: .undo), label: "撤销", enabled: buffer.canUndo, action: buffer.undo),
            EditorTool(icon: Image(editor: .redo), label: "重做", enabled: buffer.canRedo, action: buffer.redo),
        ]
        return HStack(spacing: 0) {
            ForEach(Array(tools.enumerated()), id: \.offset) { _, tool in
                ToolButton(tool: tool, buffer: buffer, alertFold: .constant(.fixed))
            }
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 工具栏的一格：有菜单的点了弹出菜单，菜单开着时图标是主色
private struct ToolButton: View {
    let tool: EditorTool
    let buffer: EditorBuffer
    @Binding var alertFold: AlertFold
    @State private var menuOpen = false

    var body: some View {
        PlainIconButton(tool.label, size: buttonSize, action: { if tool.menu != nil { menuOpen = true } else { tool.action() } }) {
            tool.icon.sized(iconSize)
        }
        .foregroundStyle(tool.active || menuOpen ? Theme.primary : Theme.onSurfaceVariant)
        .disabled(!tool.enabled)
        .popupMenu(isPresented: $menuOpen) {
            switch tool.menu {
            case .alert?: AlertMenu(fold: $alertFold) { buffer.insertAlert($0, fold: alertFold) }
            case .fold?:
                PopupMenuItem("折叠块") { buffer.apply(.details) }
                PopupMenuItem("标签页") { buffer.apply(.tabs) }
            case nil: EmptyView()
            }
        }
    }
}

/// 插入提示块的菜单：上面五种类型，点一种插入；下面一组是折叠方式，带勾的是现在的，点了换勾、菜单不关
private struct AlertMenu: View {
    @Binding var fold: AlertFold
    let onInsert: (AlertKind) -> Void

    var body: some View {
        ForEach(AlertKind.allCases, id: \.self) { kind in
            PopupMenuItem(kind.label, icon: Image(icon: kind.icon), iconTint: Theme.alertAccent(kind)) { onInsert(kind) }
        }
        PopupMenuGap()
        ForEach([AlertFold.fixed, .open, .closed], id: \.self) { option in
            PopupMenuItem(option.label, checked: option == fold, closes: false) { fold = option }
        }
    }
}

extension AlertKind {
    fileprivate var label: String {
        switch self {
        case .note: "笔记"
        case .tip: "提示"
        case .important: "重要"
        case .warning: "警告"
        case .caution: "注意"
        }
    }
}

extension AlertFold {
    fileprivate var label: String {
        switch self {
        case .fixed: "不折叠"
        case .open: "可折叠，默认展开"
        case .closed: "可折叠，默认收起"
        }
    }
}
