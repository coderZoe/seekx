import SeekXCore
import SeekXUI
import SwiftUI
import UIKit

/// 卡片上下和字隔多远，卡片不贴着字
nonisolated private let cardGap: CGFloat = 6
/// 卡片上去掉这段引用的叉：图标多大、能点的地方多大
private let removeIcon: CGFloat = 16
private let removeTarget: CGFloat = 28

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

/// 编辑框的排版（TextKit 1）。草稿里站点"回复""引用"按钮写进去的标记显示成胶囊和卡片，框里存的还是原文：
/// 回复标记只排第一个字，占胶囊那么宽，标记中间不换行，别的字不画；引用块只排第一个字，宽度为 0，别的字不画，第一行的高度换成卡片的高度，后面几行高度为 0。
/// 每个标记的第一个字都要排上：系统会把换行后面不画的字接到上一行末尾，引用块第一行要是全不画，就接到了上一行，卡片那一行认不出来。
/// 胶囊和卡片是盖在空出来的位置上的视图，多大在排的时候问它们（`size`）。
/// 字一改（打字、撤销、粘贴、程序改字都经过 `processEditing`），就照站点规则重新认一遍标记，原来和现在标记占的地方跟着这次改动一起交给系统重排。
/// 这时字还没改完，系统不许排版，所以只把范围报上去，不自己要求重排，也不算位置
nonisolated final class DraftMarkLayout: NSLayoutManager, NSLayoutManagerDelegate {
    /// 草稿所在的帖子，只认指向它的标记；为 nil 时（不在帖子里）没有标记
    var postId: Int?

    /// 现在框里的标记，按位置先后
    private(set) var shown: [ShownMark] = []

    /// 认完标记时调，字还没改完：盖在上面的视图跟着建、去掉，不能碰排版
    var onChange: ([ShownMark]) -> Void = { _ in }

    /// 盖在标记上的视图多大：胶囊按内容，卡片按给的宽度
    var size: (ShownMark, _ width: CGFloat) -> CGSize = { _, _ in .zero }

    override init() {
        super.init()
        delegate = self
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func processEditing(for textStorage: NSTextStorage, edited editMask: NSTextStorage.EditActions, range newCharRange: NSRange, changeInLength delta: Int, invalidatedRange invalidatedCharRange: NSRange) {
        var invalidated = invalidatedCharRange
        if editMask.contains(.editedCharacters) {
            let before = shown.map { moved($0.range, edited: newCharRange, delta: delta) }
            let text = textStorage.string as NSString
            shown = NodeSeek.draftMarks(textStorage.string, postId: postId).map { ShownMark($0, in: text) }
            for range in before + shown.map(\.range) { invalidated = NSUnionRange(invalidated, range) }
            onChange(shown)
        }
        super.processEditing(for: textStorage, edited: editMask, range: newCharRange, changeInLength: delta, invalidatedRange: invalidated)
    }

    /// 占着 index 这个字的标记
    func mark(at index: Int) -> ShownMark? {
        shown.first { NSLocationInRange(index, $0.range) }
    }

    /// 盖在标记上的视图在文字框里的位置（不含文字框的内边距）：胶囊放在它那个字的位置、那一行的正中，卡片占满宽、放在那一行留出的空里
    func frame(of mark: ShownMark, size: CGSize, lineHeight: CGFloat, in container: NSTextContainer) -> CGRect {
        let glyph = glyphIndexForCharacter(at: mark.range.location)
        let line = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        if mark.isQuote { return CGRect(x: 0, y: line.minY + cardGap, width: container.size.width, height: size.height) }
        let box = boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
        return CGRect(x: box.minX, y: line.minY + (lineHeight - size.height) / 2, width: size.width, height: size.height)
    }

    // MARK: 排版代理

    /// 标记里的字：第一个字当作控制字（怎么排由 `shouldUse` 定），别的字不画；引用块里的换行照常
    func layoutManager(_ layoutManager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>, properties props: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes charIndexes: UnsafePointer<Int>, font aFont: UIFont, forGlyphRange glyphRange: NSRange) -> Int {
        guard !shown.isEmpty, let text = textStorage?.string as NSString? else { return 0 }
        let count = glyphRange.length
        var properties = Array(UnsafeBufferPointer(start: props, count: count))
        var changed = false
        for slot in 0..<count {
            let index = charIndexes[slot]
            guard let mark = mark(at: index) else { continue }
            if mark.isQuote, text.character(at: index) == newline { continue }
            properties[slot] = index == mark.range.location ? .controlCharacter : .null
            changed = true
        }
        guard changed else { return 0 }
        properties.withUnsafeBufferPointer { setGlyphs(glyphs, properties: $0.baseAddress!, characterIndexes: charIndexes, font: aFont, forGlyphRange: glyphRange) }
        return count
    }

    /// 标记的第一个字：回复标记占胶囊那么宽，引用块宽度为 0
    func layoutManager(_ layoutManager: NSLayoutManager, shouldUse action: NSLayoutManager.ControlCharacterAction, forControlCharacterAt charIndex: Int) -> NSLayoutManager.ControlCharacterAction {
        guard let mark = mark(at: charIndex), charIndex == mark.range.location else { return action }
        return mark.isQuote ? .zeroAdvancement : .whitespace
    }

    /// 回复标记的第一个字占胶囊那么宽
    func layoutManager(_ layoutManager: NSLayoutManager, boundingBoxForControlGlyphAt glyphIndex: Int, for textContainer: NSTextContainer, proposedLineFragment proposedRect: CGRect, glyphPosition: CGPoint, characterIndex charIndex: Int) -> CGRect {
        guard let mark = mark(at: charIndex) else { return .zero }
        return CGRect(origin: glyphPosition, size: CGSize(width: size(mark, textContainer.size.width).width, height: proposedRect.height))
    }

    /// 回复标记中间不换行，放不下时整个挪到下一行
    func layoutManager(_ layoutManager: NSLayoutManager, shouldBreakLineByWordBeforeCharacterAt charIndex: Int) -> Bool {
        guard let mark = mark(at: charIndex), !mark.isQuote else { return true }
        return charIndex == mark.range.location
    }

    /// 引用块第一行的高度换成卡片的高度（上下各留一点空），后面几行高度为 0
    func layoutManager(_ layoutManager: NSLayoutManager, shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<CGRect>, lineFragmentUsedRect: UnsafeMutablePointer<CGRect>, baselineOffset: UnsafeMutablePointer<CGFloat>, in textContainer: NSTextContainer, forGlyphRange glyphRange: NSRange) -> Bool {
        let first = characterIndexForGlyph(at: glyphRange.location)
        guard let mark = mark(at: first), mark.isQuote else { return false }
        let height = first == mark.range.location ? size(mark, textContainer.size.width).height + cardGap * 2 : 0
        lineFragmentRect.pointee.size.height = height
        lineFragmentUsedRect.pointee.size.height = height
        return true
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
