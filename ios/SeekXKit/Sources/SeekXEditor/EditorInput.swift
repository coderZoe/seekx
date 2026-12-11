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

/// 编辑器的文字框（新一代排版 TextKit 2，标记怎么显示见 `DraftMarkDisplay`）：放进窗口时还要键盘就要过来；字体和行距跟着系统的文字大小。
/// 草稿里的回复标记、引用块显示成盖在上面的胶囊和卡片（`MarkOverlay`）；光标不停在标记中间，删字碰到标记时整个删掉
final class EditorTextView: UITextView {
    var wantsFocus = false
    /// 新建的胶囊和卡片照它画
    var look = MarkLook()
    private var scale: CGFloat = 0
    private var attributes: [NSAttributedString.Key: Any] = [:]
    /// 框里的字和每一段的显示样子；文字框不留着它，由这里留着
    private let content: NSTextContentStorage
    private let display: DraftMarkDisplay
    /// 盖在标记上的视图，和 `display.shown` 一一对应
    private var overlays: [MarkOverlay] = []

    /// 一行字有多高
    var lineHeight: CGFloat { TextStyle.bodyLarge.lineHeight * scale }

    init(postId: Int?) {
        content = NSTextContentStorage()
        display = DraftMarkDisplay()
        display.postId = postId
        let layout = NSTextLayoutManager()
        content.addTextLayoutManager(layout)
        let container = NSTextContainer(size: CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.textContainer = container
        super.init(frame: .zero, textContainer: container)
        content.delegate = display
        content.textStorage?.delegate = display
        // 排版在主线程上做，回调都在主线程上
        display.onChange = { [unowned self] shown in MainActor.assumeIsolated { showMarks(shown) } }
        display.size = { [unowned self] mark in MainActor.assumeIsolated { overlay(of: mark)?.size(width: textContainer.size.width) ?? .zero } }
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, wantsFocus, !isFirstResponder { becomeFirstResponder() }
    }

    /// 胶囊、卡片的大小变了的，它们那几段重新生成显示样子再排，按内容长高时外面重新量高度；排好后把它们放到位置上
    override func layoutSubviews() {
        let resized = overlays.filter(\.resized)
        if !resized.isEmpty, let storage = content.textStorage {
            storage.beginEditing()
            for overlay in resized {
                overlay.resized = false
                storage.edited(.editedAttributes, range: overlay.mark.range, changeInLength: 0)
            }
            storage.endEditing()
            invalidateIntrinsicContentSize()
        }
        super.layoutSubviews()
        placeMarks()
    }

    /// 点在标记上时光标放到离点近的那一头：胶囊看左右，卡片看上下
    override func closestPosition(to point: CGPoint) -> UITextPosition? {
        guard let position = super.closestPosition(to: point) else { return nil }
        let index = offset(from: beginningOfDocument, to: position)
        guard let overlay = overlays.first(where: { $0.mark.range.location < index && index < NSMaxRange($0.mark.range) }) else { return position }
        let range = overlay.mark.range
        let frame = overlay.view.frame
        let before = overlay.mark.isQuote ? point.y < frame.midY : point.x < frame.midX
        return self.position(from: beginningOfDocument, offset: before ? range.location : NSMaxRange(range))
    }

    /// 标记在编辑框里占着的那几段
    var markRanges: [NSRange] {
        display.shown.map(\.range)
    }

    /// 光标不停在标记中间：从标记后面往回移进来的停在标记前面，别的停在后面；选中的范围碰到标记就把整个标记包进去。previous 是变之前的选中范围
    func keepSelectionOutOfMarks(previous: NSRange) {
        let current = selectedRange
        var next = current
        if current.length == 0 {
            guard let mark = markRanges.first(where: { $0.location < current.location && current.location < NSMaxRange($0) }) else { return }
            next.location = previous.location >= NSMaxRange(mark) ? mark.location : NSMaxRange(mark)
        } else {
            next = rangeCoveringMarks(current)
        }
        if next != current { selectedRange = next }
    }

    /// range 连同它碰到的标记：标记只要有一部分在里面，整个标记都算进来
    func rangeCoveringMarks(_ range: NSRange) -> NSRange {
        var lower = range.location
        var upper = NSMaxRange(range)
        for mark in markRanges where NSIntersectionRange(mark, range).length > 0 {
            lower = min(lower, mark.location)
            upper = max(upper, NSMaxRange(mark))
        }
        return NSRange(location: lower, length: upper - lower)
    }

    /// 把 range 换成 text，光标放在换上的字后面；和打字一样记进撤销，再告诉外面字变了
    func replaceCharacters(in range: NSRange, with text: String) {
        guard let start = position(from: beginningOfDocument, offset: range.location),
              let end = position(from: start, offset: range.length),
              let textRange = textRange(from: start, to: end) else { return }
        replace(textRange, withText: text)
        selectedRange = NSRange(location: range.location + (text as NSString).length, length: 0)
        delegate?.textViewDidChange?(self)
    }

    /// 改字时认出来的标记（字还没改完，不碰排版）：按内容认，还在的视图接着用，新的建，没了的去掉；放到哪等这个框排版时再算
    private func showMarks(_ shown: [ShownMark]) {
        var spare = overlays
        overlays = shown.map { mark in
            if let index = spare.firstIndex(where: { $0.shows(mark) }) {
                let overlay = spare.remove(at: index)
                overlay.mark = mark
                return overlay
            }
            let overlay = MarkOverlay(mark, look: look, onResize: { [weak self] in self?.setNeedsLayout() }, onRemove: { [weak self] mark in self?.removeQuote(mark) })
            addSubview(overlay.view)
            return overlay
        }
        spare.forEach { $0.view.removeFromSuperview() }
        setNeedsLayout()
    }

    private func overlay(of mark: ShownMark) -> MarkOverlay? {
        overlays.first { $0.mark.range.location == mark.range.location }
    }

    /// 胶囊和卡片放到排好的位置上
    private func placeMarks() {
        guard !overlays.isEmpty, let layout = textLayoutManager else { return }
        let width = textContainer.size.width
        for overlay in overlays {
            let size = overlay.size(width: width)
            guard let frame = display.frame(of: overlay.mark, size: size, width: width, in: layout) else { continue }
            overlay.view.frame = frame.offsetBy(dx: textContainerInset.left, dy: textContainerInset.top)
        }
    }

    /// 卡片上的叉：去掉整段引用，连同引用按钮写在后面的空行
    private func removeQuote(_ mark: ShownMark) {
        guard case .quote(let range, _, let removeEnd) = mark.mark else { return }
        replaceCharacters(in: NSRange(location: range.location, length: removeEnd - range.location), with: "")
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
