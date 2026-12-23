import SeekXCore
import SeekXUI
import SwiftUI
import UIKit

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
