import SeekXUI
import SwiftUI
import UIKit

/// 输入框里的字离四边多远
private let inputPadding: CGFloat = 16

/// 编辑器的输入区：系统的文字框（TextKit 2）；scrolls 为 true 时超出了自己上下滚动，为 false 时按内容长高、放进外面的滚动里。
/// focused 是要不要键盘，用户点了框、键盘被系统收起时跟着改；没写字时框里写 placeholder（网页输入框里的原话）
struct EditorInput: View {
    let buffer: EditorBuffer
    let placeholder: String
    @Binding var focused: Bool
    var scrolls = true
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        EditorTextField(buffer: buffer, focused: $focused, scale: typeSize.textScale, scrolls: scrolls, shown: scrolls ? "" : buffer.text)
            .overlay(alignment: .topLeading) {
                if buffer.text.isEmpty {
                    Text(placeholder)
                        .textStyle(.bodyLarge)
                        .foregroundStyle(Theme.outline)
                        .padding(inputPadding)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

private struct EditorTextField: UIViewRepresentable {
    let buffer: EditorBuffer
    @Binding var focused: Bool
    let scale: CGFloat
    let scrolls: Bool
    /// 不自己滚时是框里的字：字变了外面要重新量高度
    let shown: String

    func makeCoordinator() -> Coordinator {
        Coordinator(buffer: buffer, focused: $focused)
    }

    func makeUIView(context: Context) -> EditorTextView {
        let view = EditorTextView(usingTextLayoutManager: true)
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(top: inputPadding, left: inputPadding, bottom: inputPadding, right: inputPadding)
        view.textContainer.lineFragmentPadding = 0
        view.tintColor = Theme.primary.uiColor
        view.isScrollEnabled = scrolls
        view.alwaysBounceVertical = scrolls
        view.keyboardDismissMode = .none
        view.delegate = context.coordinator
        view.style(scale: scale)
        view.show(buffer.text)
        view.selectedRange = buffer.selection
        buffer.view = view
        context.coordinator.watchUndo()
        return view
    }

    func updateUIView(_ view: EditorTextView, context: Context) {
        context.coordinator.focused = $focused
        view.style(scale: scale)
        view.wantsFocus = focused
        if focused, !view.isFirstResponder, view.window != nil {
            view.becomeFirstResponder()
        } else if !focused, view.isFirstResponder {
            view.resignFirstResponder()
        }
    }

    /// 不自己滚时按内容的高度排：宽度给多少用多少
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: EditorTextView, context: Context) -> CGSize? {
        guard !scrolls, let width = proposal.width, width.isFinite else { return nil }
        return CGSize(width: width, height: ceil(uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height))
    }

    static func dismantleUIView(_ view: EditorTextView, coordinator: Coordinator) {
        if coordinator.buffer.view === view { coordinator.buffer.view = nil }
    }

    /// 接管文字框的改动：字、选中范围、撤销记录交给 buffer，拿到或丢了键盘交给 focused
    final class Coordinator: NSObject, UITextViewDelegate {
        let buffer: EditorBuffer
        var focused: Binding<Bool>
        private var undoWatchers: [NSObjectProtocol] = []

        init(buffer: EditorBuffer, focused: Binding<Bool>) {
            self.buffer = buffer
            self.focused = focused
        }

        isolated deinit {
            undoWatchers.forEach(NotificationCenter.default.removeObserver)
        }

        func textViewDidChange(_ textView: UITextView) {
            buffer.syncFromView(textView)
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            buffer.syncFromView(textView)
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !focused.wrappedValue { focused.wrappedValue = true }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            if focused.wrappedValue { focused.wrappedValue = false }
        }

        /// 撤销记录在一次输入的那一组收尾、撤销、重做时变，那时再看能不能撤销、重做
        func watchUndo() {
            let names: [Notification.Name] = [.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange]
            undoWatchers = names.map { name in
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                    let source = (note.object as AnyObject?).map(ObjectIdentifier.init)
                    MainActor.assumeIsolated {
                        guard let self, let view = self.buffer.view, source == view.undoManager.map(ObjectIdentifier.init) else { return }
                        self.buffer.syncUndo(view)
                    }
                }
            }
        }
    }
}

/// 编辑器的文字框：放进窗口时还要键盘就要过来；字体和行距跟着系统的文字大小
final class EditorTextView: UITextView {
    var wantsFocus = false
    private var scale: CGFloat = 0
    private var attributes: [NSAttributedString.Key: Any] = [:]

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, wantsFocus, !isFirstResponder { becomeFirstResponder() }
    }

    /// 换成 text，用编辑框的字体和行距
    func show(_ text: String) {
        attributedText = NSAttributedString(string: text, attributes: attributes)
        typingAttributes = attributes
    }

    /// 按系统的文字大小（scale）定字体和行距，变了才换
    func style(scale: CGFloat) {
        guard scale != self.scale else { return }
        self.scale = scale
        let style = TextStyle.bodyLarge
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = style.lineSpacing(scale: scale)
        attributes = [.font: style.uiFont(scale: scale), .foregroundColor: Theme.onSurface.uiColor, .paragraphStyle: paragraph]
        let selection = selectedRange
        show(text ?? "")
        selectedRange = selection
    }
}
