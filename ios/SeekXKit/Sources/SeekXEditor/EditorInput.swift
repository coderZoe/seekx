import SeekXUI
import SwiftUI
import UIKit

/// 编辑器的输入框里字离四边多远
private let inputPadding = EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)
/// 私信输入条里字离左右、上下多远
private let messagePadding = EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16)

/// 文字框怎么排：fills 占满给的地方，超出了在框里滚；grows 按内容长高、最矮 atLeast，放进外面的滚动里；upTo 按内容长高、最多这么多行，再多在框里滚。
/// 看起来是输入框的地方都是文字框本身，空着的地方点了也是在框里打字
private enum InputSizing: Equatable {
    case fills
    case grows(atLeast: CGFloat)
    case upTo(lines: Int)

    /// 超出了在框里滚；按内容长高的不滚，由外面的滚动管
    var scrolls: Bool {
        if case .grows = self { false } else { true }
    }
}

/// 编辑器的输入区：系统的文字框；scrolls 为 true 时超出了自己上下滚动，为 false 时按内容长高、最矮 minHeight，放进外面的滚动里。
/// 草稿里指向帖子 postId 的回复标记显示成胶囊、引用块显示成卡片（`DraftMarkDisplay`），存的还是原文；people 是名字对应的 uid（头像用）。
/// focused 是要不要键盘，用户点了框、键盘被系统收起时跟着改；没写字时框里写 placeholder（网页输入框里的原话）
struct EditorInput: View {
    @ObservedObject var buffer: EditorBuffer
    let placeholder: String
    var postId: Int?
    var people: [String: Int] = [:]
    @Binding var focused: Bool
    var scrolls = true
    var minHeight: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let sizing: InputSizing = scrolls ? .fills : .grows(atLeast: minHeight)
        EditorTextField(buffer: buffer, focused: $focused, scale: typeSize.textScale, sizing: sizing, insets: inputPadding, shown: scrolls ? "" : buffer.text, postId: postId, people: people)
            .overlay(alignment: .topLeading) {
                Placeholder(text: placeholder, shown: buffer.text.isEmpty, color: Theme.outline).padding(inputPadding)
            }
    }
}

/// 按内容长高的输入框，最多 maxLines 行，再多在框里上下滚动；没写字时写 placeholder。私信输入条用，工具栏的按钮照样改它
public struct MessageField: View {
    @ObservedObject private var buffer: EditorBuffer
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
    @ObservedObject private var buffer: EditorBuffer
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
            EditorTextField(buffer: buffer, focused: $focused, scale: typeSize.textScale, sizing: .grows(atLeast: lowest), insets: insets, shown: buffer.text)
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
    /// 草稿所在的帖子，指向它的回复标记、引用块显示成胶囊和卡片；不在帖子里时为 nil
    var postId: Int?
    var people: [String: Int] = [:]

    func makeCoordinator() -> Coordinator {
        Coordinator(buffer: buffer, focused: $focused)
    }

    func makeUIView(context: Context) -> EditorTextView {
        let view = EditorTextView(postId: postId)
        view.look = look(context.environment)
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(top: insets.top, left: insets.leading, bottom: insets.bottom, right: insets.trailing)
        view.textContainer.lineFragmentPadding = 0
        view.tintColor = Theme.primary.uiColor
        view.isScrollEnabled = sizing.scrolls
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
        view.look = look(context.environment)
        view.style(scale: scale)
        view.wantsFocus = focused
        if focused, !view.isFirstResponder, view.window != nil {
            view.becomeFirstResponder()
        } else if !focused, view.isFirstResponder {
            view.resignFirstResponder()
        }
    }

    /// 按内容长高时量出要多高：宽度给多少用多少，不矮于最矮的高度；最多几行时高出的在框里滚
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: EditorTextView, context: Context) -> CGSize? {
        guard sizing != .fills, let width = proposal.width, width.isFinite else { return nil }
        let content = ceil(uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
        switch sizing {
        case .fills:
            return nil
        case .grows(let lowest):
            return CGSize(width: width, height: max(content, lowest))
        case .upTo(let lines):
            let most = ceil(CGFloat(lines) * uiView.lineHeight + insets.top + insets.bottom)
            return CGSize(width: width, height: min(content, most))
        }
    }

    static func dismantleUIView(_ view: EditorTextView, coordinator: Coordinator) {
        if coordinator.buffer.view === view { coordinator.buffer.view = nil }
    }

    /// 胶囊和卡片要的东西：头像对应的 uid，取站点图片用外面环境里的
    private func look(_ environment: EnvironmentValues) -> MarkLook {
        MarkLook(people: people, siteImage: environment.siteImage, siteImageVersions: environment.siteImageVersions)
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
            (textView as? EditorTextView)?.keepSelectionOutOfMarks(previous: buffer.selection)
            buffer.syncFromView(textView)
        }

        /// 删字碰到标记时连同整个标记一起删，不会只剩半个
        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard text.isEmpty, let view = textView as? EditorTextView else { return true }
            let whole = view.rangeCoveringMarks(range)
            guard whole != range else { return true }
            view.replaceCharacters(in: whole, with: "")
            return false
        }

        /// 写作工具不改写标记：回复标记、引用块是站点规则认的格式，改了就不是标记了
        @available(iOS 18.0, *)
        func textView(_ textView: UITextView, writingToolsIgnoredRangesInEnclosingRange enclosingRange: NSRange) -> [NSValue] {
            guard let view = textView as? EditorTextView else { return [] }
            return view.markRanges.filter { NSIntersectionRange($0, enclosingRange).length > 0 }.map { NSValue(range: $0) }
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
