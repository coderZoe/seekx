import SeekXUI
import SwiftUI
import UIKit

/// 编辑器的输入框里字离四边多远
private let inputPadding = EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)
/// 私信输入条里字离左右、上下多远
private let messagePadding = EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16)

/// 文字框怎么排：fills 占满给的地方，超出了在框里滚；grows 按内容长高，放进外面的滚动里；upTo 按内容长高、最多这么多行，再多在框里滚
private enum InputSizing: Equatable {
    case fills, grows
    case upTo(lines: Int)
}

/// 编辑器的输入区：系统的文字框（TextKit 2）；scrolls 为 true 时超出了自己上下滚动，为 false 时按内容长高、放进外面的滚动里。
/// focused 是要不要键盘，用户点了框、键盘被系统收起时跟着改；没写字时框里写 placeholder（网页输入框里的原话）
struct EditorInput: View {
    let buffer: EditorBuffer
    let placeholder: String
    @Binding var focused: Bool
    var scrolls = true
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let sizing: InputSizing = scrolls ? .fills : .grows
        EditorTextField(buffer: buffer, focused: $focused, scale: typeSize.textScale, sizing: sizing, insets: inputPadding, shown: scrolls ? "" : buffer.text)
            .overlay(alignment: .topLeading) {
                Placeholder(text: placeholder, shown: buffer.text.isEmpty, color: Theme.outline).padding(inputPadding)
            }
    }
}

/// 按内容长高的输入框，最多 maxLines 行，再多在框里上下滚动；没写字时写 placeholder。私信输入条用，工具栏的按钮照样改它
public struct MessageField: View {
    private let buffer: EditorBuffer
    private let placeholder: String
    private let maxLines: Int
    @State private var focused = false
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(buffer: EditorBuffer, placeholder: String, maxLines: Int) {
        self.buffer = buffer
        self.placeholder = placeholder
        self.maxLines = maxLines
    }

    public var body: some View {
        EditorTextField(buffer: buffer, focused: $focused, scale: typeSize.textScale, sizing: .upTo(lines: maxLines), insets: messagePadding, shown: buffer.text)
            .overlay(alignment: .topLeading) {
                Placeholder(text: placeholder, shown: buffer.text.isEmpty, color: Theme.fadedText).padding(messagePadding)
            }
    }
}

/// 多行输入框：和 `FormField` 一个样子，至少 minLines 行高，字多了往下长；没写字时框里写 placeholder；footer 放在框里文字下面，比如签名的格式工具。
/// 文字在 buffer 里，工具按钮照样改它；focused 是要不要键盘
public struct EditorTextArea<Footer: View>: View {
    private let buffer: EditorBuffer
    private let placeholder: String?
    private let minLines: Int
    @Binding private var focused: Bool
    private let footer: Footer
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(buffer: EditorBuffer, placeholder: String?, minLines: Int = 4, focused: Binding<Bool>, @ViewBuilder footer: () -> Footer) {
        self.buffer = buffer
        self.placeholder = placeholder
        self.minLines = minLines
        _focused = focused
        self.footer = footer()
    }

    public var body: some View {
        let insets = EdgeInsets(top: fieldPadding, leading: fieldPadding, bottom: fieldPadding, trailing: fieldPadding)
        let lowest = CGFloat(minLines) * TextStyle.bodyLarge.lineHeight * typeSize.textScale + fieldPadding * 2
        FieldArea {
            EditorTextField(buffer: buffer, focused: $focused, scale: typeSize.textScale, sizing: .grows, insets: insets, shown: buffer.text)
                .frame(minHeight: lowest)
                .overlay(alignment: .topLeading) {
                    if let placeholder {
                        Placeholder(text: placeholder, shown: buffer.text.isEmpty, color: Theme.outline).padding(insets)
                    }
                }
        } footer: {
            footer
        }
    }
}

/// 没写字时框里的提示字，点不到、读屏不念（读屏念输入框自己的）
private struct Placeholder: View {
    let text: String
    let shown: Bool
    let color: ThemeColor

    var body: some View {
        if shown {
            Text(text)
                .textStyle(.bodyLarge)
                .foregroundStyle(color)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private struct EditorTextField: UIViewRepresentable {
    let buffer: EditorBuffer
    @Binding var focused: Bool
    let scale: CGFloat
    let sizing: InputSizing
    /// 字离框边多远
    let insets: EdgeInsets
    /// 按内容长高时是框里的字：字变了外面要重新量高度
    let shown: String

    func makeCoordinator() -> Coordinator {
        Coordinator(buffer: buffer, focused: $focused)
    }

    func makeUIView(context: Context) -> EditorTextView {
        let view = EditorTextView(usingTextLayoutManager: true)
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(top: insets.top, left: insets.leading, bottom: insets.bottom, right: insets.trailing)
        view.textContainer.lineFragmentPadding = 0
        view.tintColor = Theme.primary.uiColor
        view.isScrollEnabled = sizing != .grows
        view.alwaysBounceVertical = sizing == .fills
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

    /// 按内容长高时量出要多高：宽度给多少用多少，最多几行时高出的在框里滚
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: EditorTextView, context: Context) -> CGSize? {
        guard sizing != .fills, let width = proposal.width, width.isFinite else { return nil }
        let content = ceil(uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
        guard case .upTo(let lines) = sizing else { return CGSize(width: width, height: content) }
        let most = ceil(CGFloat(lines) * uiView.lineHeight + insets.top + insets.bottom)
        return CGSize(width: width, height: min(content, most))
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

    /// 一行字有多高
    var lineHeight: CGFloat { TextStyle.bodyLarge.lineHeight * scale }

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
