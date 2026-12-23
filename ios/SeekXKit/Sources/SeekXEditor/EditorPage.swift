import SeekXUI
import SwiftUI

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
