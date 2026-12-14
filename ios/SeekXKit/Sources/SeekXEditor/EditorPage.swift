import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let chipHeight: CGFloat = 32
private let chipIcon: CGFloat = 16
private let chipArrow: CGFloat = 18

/// 打开编辑页时光标先放在哪：标题，或者正文末尾
public enum StartFocus: Sendable {
    case title, content
}

/// 盖满整屏的编辑页，放在 `risingPage` 里：从底下升起，和编辑面板一样但没有半屏、不能拖；点关闭时落下去，由盖层把 item 改回 nil 告诉外面。
/// title 不为 nil 时正文上面是标题框，标题和正文一起上下滚动；accessory 是工具栏上方的选项（阅读限制这类）；startFocus 是打开时光标先放在哪；
/// sent 变成 true（发出去了）时自己落下去，这一层撤下以后做 afterSent（发帖后打开新帖）。iPad 上内容不超过页面的宽度、居中
public struct EditorPage<Accessory: View>: View {
    private let session: EditorSession
    private let titleText: EditorBuffer?
    private let tools: EditorTools
    private let submitting: Bool
    private let sent: Bool
    private let afterSent: (() -> Void)?
    private let onSubmit: () -> Void
    private let toasts: ToastState
    private let startFocus: StartFocus
    private let accessory: () -> Accessory
    @EnvironmentObject private var modal: ModalPresentation
    @StateObject private var keyboard = KeyboardArea()
    @State private var focused = false
    @State private var previewing = false
    @FocusState private var titleFocused: Bool

    public init(
        session: EditorSession,
        title: EditorBuffer?,
        tools: EditorTools,
        submitting: Bool,
        sent: Bool,
        afterSent: (() -> Void)? = nil,
        onSubmit: @escaping () -> Void,
        toasts: ToastState,
        startFocus: StartFocus,
        @ViewBuilder accessory: @escaping () -> Accessory
    ) {
        self.session = session
        titleText = title
        self.tools = tools
        self.submitting = submitting
        self.sent = sent
        self.afterSent = afterSent
        self.onSubmit = onSubmit
        self.toasts = toasts
        self.startFocus = startFocus
        self.accessory = accessory
    }

    public var body: some View {
        ZStack {
            if modal.isShown {
                page.transition(.move(edge: .bottom))
            }
        }
        .onChange(of: sent) { now in
            if now { modal.dismiss(then: afterSent) }
        }
    }

    private var page: some View {
        GeometryReader { proxy in
            let stickerArea = keyboard.stickers && !previewing ? max(keyboard.panelHeight - proxy.safeAreaInsets.bottom, 0) : 0
            EditorPanel(
                session: session,
                tools: tools,
                choices: tools.choices,
                keyboard: keyboard,
                focused: $focused,
                previewing: $previewing,
                stickerArea: stickerArea,
                grip: false,
                needsText: false,
                submitting: submitting,
                onSubmit: onSubmit,
                onClose: { modal.dismiss() },
                toasts: toasts,
                header: titleText.map { PostTitleField(text: $0, focused: $titleFocused) { focused = true } },
                accessory: accessory()
            )
            .pageWidth()
            .frame(maxWidth: .infinity)
        }
        .background(Theme.sheetSurface, ignoresSafeAreaEdges: .all)
        .onPresented {
            if startFocus == .title, titleText != nil { titleFocused = true } else { focused = true }
        }
        .onChange(of: titleFocused) { now in
            if now { keyboard.stickers = false }
        }
    }
}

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

/// 发出去之前的扣费确认：有扣费说明时先弹确认框（`feeAlert`），点"继续"才发
public final class FeeConfirm: ObservableObject {
    /// 在问的这一次：扣费说明和点"继续"后发出去的事，没弹框时为 nil
    @Published fileprivate(set) var pending: PendingFee?

    public init() {}

    /// fee 为 nil 时直接 send，否则弹框问过再 send
    public func check(_ fee: String?, send: @escaping () -> Void) {
        guard let fee else { return send() }
        pending = PendingFee(fee: fee, send: send)
    }

    fileprivate func close() {
        pending = nil
    }
}

/// 一次要问的扣费：确认框收起以后才做"继续"，所以框里拿着要发的事本身
struct PendingFee {
    let fee: String
    let send: () -> Void
}

extension View {
    /// `FeeConfirm` 要问时弹出的确认框
    public func feeAlert(_ confirm: FeeConfirm) -> some View {
        modifier(FeeAlertModifier(confirm: confirm))
    }
}

private struct FeeAlertModifier: ViewModifier {
    @ObservedObject var confirm: FeeConfirm

    func body(content: Content) -> some View {
        content.modal(item: Binding(get: { confirm.pending }, set: { if $0 == nil { confirm.close() } })) { pending in
            AlertDialog(title: "确认", message: pending.fee, actions: [DialogAction("取消"), DialogAction("继续", action: pending.send)])
        }
    }
}
