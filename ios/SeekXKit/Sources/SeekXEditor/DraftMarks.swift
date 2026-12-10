import SeekXCore
import SeekXUI
import SwiftUI
import UIKit

/// 卡片上下和字隔多远，卡片不贴着字
nonisolated private let cardGap: CGFloat = 6
/// 卡片上去掉这段引用的叉：图标多大、能点的地方多大
private let removeIcon: CGFloat = 16
private let removeTarget: CGFloat = 28
/// 藏起来的字的字号、藏起来的行的行高：几乎不占地方
nonisolated private let hiddenSize: CGFloat = 0.01

nonisolated private let newline = UInt16(UnicodeScalar("\n").value)

/// 编辑框里显示成胶囊、卡片的一个标记：mark 是站点规则认出来的，range 是在编辑框里被它占掉的一段（引用块连同后面那个换行，下一段从卡片下面另起一行）
nonisolated struct ShownMark: Sendable {
    let mark: DraftMark
    let range: NSRange

    init(_ mark: DraftMark, in text: NSString) {
        self.mark = mark
        var range = mark.range
        if case .quote = mark, NSMaxRange(range) < text.length, text.character(at: NSMaxRange(range)) == newline { range.length += 1 }
        self.range = range
    }

    var isQuote: Bool {
        if case .quote = mark { true } else { false }
    }
}

/// 编辑框里草稿标记的显示（新一代排版 TextKit 2）。草稿里站点"回复""引用"按钮写进去的标记显示成胶囊和卡片，框里存的还是原文，
/// 只在显示时换个样子（系统生成每一段的显示样子时问 `textParagraphWith`）：回复标记的第一个字透明、后面空出胶囊那么宽，其余的字缩到几乎看不见；
/// 引用块的字都缩到几乎看不见，第一行高度换成卡片的高度，后面几行高度几乎为 0。胶囊和卡片是盖在空出来的位置上的视图，多大问它们（`size`）。
/// 字一改（打字、撤销、粘贴、程序改字都经过 `willProcessEditing`），就照站点规则重新认一遍标记，原来和现在标记占的地方一起标成改过，
/// 系统改完字后重新生成这几段的显示样子再排；这时字还没改完，不排版、不算位置
nonisolated final class DraftMarkDisplay: NSObject, NSTextStorageDelegate, NSTextContentStorageDelegate {
    /// 草稿所在的帖子，只认指向它的标记；为 nil 时（不在帖子里）没有标记
    var postId: Int?

    /// 现在框里的标记，按位置先后
    private(set) var shown: [ShownMark] = []

    /// 认完标记时调，字还没改完：盖在上面的视图跟着建、去掉，不能碰排版
    var onChange: ([ShownMark]) -> Void = { _ in }

    /// 盖在标记上的视图多大：胶囊按内容，卡片按编辑框的宽度
    var size: (ShownMark) -> CGSize = { _ in .zero }

    func textStorage(_ textStorage: NSTextStorage, willProcessEditing editedMask: NSTextStorage.EditActions, range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else { return }
        let before = shown.map { moved($0.range, edited: editedRange, delta: delta) }
        let text = textStorage.string as NSString
        shown = NodeSeek.draftMarks(textStorage.string, postId: postId).map { ShownMark($0, in: text) }
        onChange(shown)
        for range in before + shown.map(\.range) {
            textStorage.edited(.editedAttributes, range: range, changeInLength: 0)
        }
    }

    func textContentStorage(_ textContentStorage: NSTextContentStorage, textParagraphWith range: NSRange) -> NSTextParagraph? {
        let marks = shown.filter { NSIntersectionRange($0.range, range).length > 0 }
        guard !marks.isEmpty, let storage = textContentStorage.textStorage else { return nil }
        let paragraph = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
        for mark in marks {
            let part = NSIntersectionRange(mark.range, range)
            let local = NSRange(location: part.location - range.location, length: part.length)
            if mark.isQuote {
                dressQuote(paragraph, local: local, head: range.location == mark.range.location, mark: mark)
            } else {
                dressReply(paragraph, local: local, mark: mark)
            }
        }
        return NSTextParagraph(attributedString: paragraph)
    }

    /// 引用块里的一段：字缩到几乎看不见；第一行的高度是卡片上下加空，后面几行高度几乎为 0
    private func dressQuote(_ paragraph: NSMutableAttributedString, local: NSRange, head: Bool, mark: ShownMark) {
        paragraph.addAttributes(hidden, range: local)
        let style = NSMutableParagraphStyle()
        if head {
            let height = size(mark).height + cardGap * 2
            style.minimumLineHeight = height
            style.maximumLineHeight = height
        } else {
            style.maximumLineHeight = hiddenSize
        }
        paragraph.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: paragraph.length))
    }

    /// 回复标记：第一个字透明、后面空出胶囊那么宽，其余的字缩到几乎看不见
    private func dressReply(_ paragraph: NSMutableAttributedString, local: NSRange, mark: ShownMark) {
        let first = NSRange(location: local.location, length: 1)
        let advance = paragraph.attributedSubstring(from: first).size().width
        paragraph.addAttributes([.foregroundColor: UIColor.clear, .kern: max(size(mark).width - advance, 0)], range: first)
        paragraph.addAttributes(hidden, range: NSRange(location: local.location + 1, length: local.length - 1))
    }

    /// 藏起来的字：透明，字号几乎为 0
    private var hidden: [NSAttributedString.Key: Any] {
        [.foregroundColor: UIColor.clear, .font: UIFont.systemFont(ofSize: hiddenSize)]
    }

    /// 盖在标记上的视图在文字框里的位置（不含文字框的内边距）：胶囊放在它那个字的位置、那一行的正中，卡片占满宽、放在那一行留出的空里；
    /// 那一段还没排时先排好
    func frame(of mark: ShownMark, size: CGSize, width: CGFloat, in layout: NSTextLayoutManager) -> CGRect? {
        guard let content = layout.textContentManager,
              let start = content.location(content.documentRange.location, offsetBy: mark.range.location),
              let end = content.location(start, offsetBy: mark.range.length),
              let range = NSTextRange(location: start, end: end) else { return nil }
        layout.ensureLayout(for: range)
        if mark.isQuote {
            guard let fragment = layout.textLayoutFragment(for: start) else { return nil }
            return CGRect(x: 0, y: fragment.layoutFragmentFrame.minY + cardGap, width: width, height: size.height)
        }
        guard let firstEnd = content.location(start, offsetBy: 1), let first = NSTextRange(location: start, end: firstEnd) else { return nil }
        var line: CGRect?
        layout.enumerateTextSegments(in: first, type: .standard, options: []) { _, segment, _, _ in
            line = segment
            return false
        }
        guard let line else { return nil }
        return CGRect(x: line.minX, y: line.midY - size.height / 2, width: size.width, height: size.height)
    }
}

/// 改字之前的一段字在改完的字里在哪：edited 是改完的字里被改的那一段，delta 是字数变了多少。
/// 在改动前面的不动，在后面的跟着挪，和改动重叠的连同改动一起算
nonisolated private func moved(_ range: NSRange, edited: NSRange, delta: Int) -> NSRange {
    if NSMaxRange(range) <= edited.location { return range }
    if range.location >= NSMaxRange(edited) - delta { return NSRange(location: range.location + delta, length: range.length) }
    let lower = min(range.location, edited.location)
    let upper = max(NSMaxRange(range) + delta, NSMaxRange(edited))
    return NSRange(location: lower, length: upper - lower)
}

/// 标记是哪一个，按内容认：前面打字、标记挪了位置也还是它，盖在上面的视图接着用
private enum MarkContent: Equatable {
    case reply(name: String, floor: Int)
    case quote(FloorQuote)

    init(_ mark: DraftMark) {
        switch mark {
        case .reply(_, let name, let floor): self = .reply(name: name, floor: floor)
        case .quote(_, let quote, _): self = .quote(quote)
        }
    }
}

/// 胶囊和卡片要的东西：名字对应的 uid（头像），怎么取站点图片
struct MarkLook {
    var people: [String: Int] = [:]
    var siteImage: @MainActor @Sendable (String, Int?) async -> LoadedImage? = { _, _ in nil }
    var siteImageVersion: @MainActor @Sendable (String) -> Int = { _ in 0 }
}

/// 盖在一个标记上的视图：回复标记是胶囊（不接点按，点了落到文字上），引用块是卡片（右上角的叉去掉这段引用）
@MainActor
final class MarkOverlay {
    var mark: ShownMark
    /// 内容的大小变了，编辑框还没按新的大小重排
    var resized = false
    fileprivate let content: MarkContent
    private let host: UIHostingController<AnyView>
    /// 量过的大小和量的时候给的宽度
    private var measured: (width: CGFloat, size: CGSize)?

    var view: UIView { host.view }

    /// onResize：内容的大小变了（图片加载完、字号变了），编辑框要重排；onRemove 是卡片上的叉，参数是这张卡片现在盖着的标记
    init(_ mark: ShownMark, look: MarkLook, onResize: @escaping () -> Void, onRemove: @escaping (ShownMark) -> Void) {
        self.mark = mark
        content = MarkContent(mark.mark)
        host = UIHostingController(rootView: AnyView(EmptyView()))
        host.view.backgroundColor = .clear
        let shape: AnyView
        switch mark.mark {
        case .reply(_, let name, let floor):
            shape = AnyView(ReplyTag([ReplyTo(uid: look.people[name], floor: floor)]).fixedSize())
            host.view.isUserInteractionEnabled = false
        case .quote(_, let quote, _):
            let card = FloorQuoteCard(quote: quote, context: editorContext(look.people), onOpen: nil) { [weak self] in
                PlainIconButton("去掉这段引用", size: removeTarget, action: { if let self { onRemove(self.mark) } }) {
                    Image(icon: .close).sized(removeIcon).foregroundStyle(Theme.outline)
                }
            }
            shape = AnyView(card.fixedSize(horizontal: false, vertical: true))
        }
        host.rootView = AnyView(
            shape
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { [weak self] _ in
                    guard let self else { return }
                    measured = nil
                    resized = true
                    onResize()
                }
                .environment(\.siteImage, look.siteImage)
                .environment(\.siteImageVersion, look.siteImageVersion)
        )
    }

    /// 多大：胶囊按内容，卡片按给的宽度。同一个宽度量一次就记着，内容的大小变了再量
    func size(width: CGFloat) -> CGSize {
        let proposed = mark.isQuote ? width : .greatestFiniteMagnitude
        if let measured, measured.width == proposed { return measured.size }
        let size = host.sizeThatFits(in: CGSize(width: proposed, height: .greatestFiniteMagnitude))
        measured = (proposed, size)
        return size
    }

    /// 是不是 mark 那个标记（按内容认）
    func shows(_ mark: ShownMark) -> Bool {
        content == MarkContent(mark.mark)
    }
}

/// 编辑框里的卡片只是显示：点了不跳，头像不弹卡片
private func editorContext(_ people: [String: Int]) -> ContentContext {
    ContentContext(
        openFloor: { _ in },
        openPost: { _, _ in },
        openUser: nil,
        openOutside: { _ in },
        openImage: { _, _ in },
        toasts: ToastState(),
        uids: people,
        imageSizes: ImageSizes(),
        blockStates: BlockStates()
    )
}
