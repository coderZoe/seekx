import SeekXCore
import SwiftUI
import UIKit

/// 表情按原图的比例和大小显示，最长的一边不超过这个值。网页最大到 100，按字号显示又太小
private let stickerMax: CGFloat = 64
/// 段首"→ #N"和引用里"↩ #N"的字号
private let markSize: CGFloat = 12
/// 行内代码的字号是正文的多少倍
private let inlineCodeScale: CGFloat = 0.85
private let inlineCodeRadius: CGFloat = 3
/// 行内代码的底比一行字上下各窄这么多
private let inlineCodeLineInset: CGFloat = 2
/// 行内代码两边留的空，底画在这个范围内
private let inlineCodePad = " "
/// 正文里可点的地方写成这种地址，冒号后面是它在 `ContentLink` 列表里的位置
private let linkScheme = "seekx-link"

extension NSAttributedString.Key {
    /// 只为显示加的字（段首的"→ #N"、引用里的"↩ #N"、行内代码两边的空），复制时去掉
    fileprivate static let shownOnly = NSAttributedString.Key("SeekXShownOnly")
}

/// 正文里可点的地方：链接、@名字、楼层号（包括段首的"→ #N"）
enum ContentLink {
    case url(String)
    case user(name: String)
    case floor(Int)
}

/// 正文里的一段文字：链接、@名字和楼层号能点，表情嵌在文字里，行内代码带圆角的底，targets 是段首要标出的"→ #N"。
/// selectable 为 true 时能拖把手选字，复制时表情换回短代码、只为显示加的字去掉，复制后提示一声；为 false 时整段不接受点击，交给外面。
/// 最多显示 maxLines 行（0 是不限），多出来的在末尾省略，clipsOverflow 为 true 时直接裁掉；linkColor 是链接、@名字和楼层号的颜色。
/// 每行怎么对齐跟着 `multilineTextAlignment`，平常靠左
public struct RichText: View {
    private let inlines: [Inline]
    private let style: TextStyle
    private let context: ContentContext
    private let targets: [Int]
    private let maxLines: Int
    private let clipsOverflow: Bool
    private let linkColor: ThemeColor
    private let selectable: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.onAccent) private var onAccent
    @Environment(\.contentHugsWidth) private var hugsWidth
    @Environment(\.contentTextColor) private var textColor
    @Environment(\.contentTextWeight) private var weight
    @Environment(\.multilineTextAlignment) private var alignment
    @Environment(\.layoutDirection) private var direction

    public init(
        _ inlines: [Inline],
        style: TextStyle,
        context: ContentContext,
        targets: [Int] = [],
        maxLines: Int = 0,
        clipsOverflow: Bool = false,
        linkColor: ThemeColor = Theme.primary,
        selectable: Bool = true
    ) {
        self.inlines = inlines
        self.style = style
        self.context = context
        self.targets = targets
        self.maxLines = maxLines
        self.clipsOverflow = clipsOverflow
        self.linkColor = linkColor
        self.selectable = selectable
    }

    public var body: some View {
        let spec = RichTextSpec(
            inlines: inlines,
            targets: targets,
            style: weight.map { style.weighted($0) } ?? style,
            scale: typeSize.textScale,
            textColor: textColor.uiColor(in: colorScheme, onAccent: onAccent),
            linkColor: linkColor.uiColor(in: colorScheme, onAccent: onAccent),
            markColor: Theme.onSurfaceVariant.uiColor(in: colorScheme, onAccent: onAccent),
            codeFill: Theme.surfaceContainerHigh.uiColor(in: colorScheme, onAccent: onAccent),
            userLinks: context.openUser != nil,
            stickerSizes: [:],
            alignment: lineAlignment
        )
        let text = RichTextView(spec: spec, maxLines: maxLines, clipsOverflow: clipsOverflow, selectable: selectable, hugsWidth: hugsWidth, context: context)
        if hasStickers {
            StickerSized(text: text, sizes: context.imageSizes)
        } else {
            text
        }
    }

    private var hasStickers: Bool {
        inlines.contains { if case .sticker = $0 { true } else { false } }
    }

    /// 每行怎么对齐：靠前跟着文字本来的方向，居中，靠后是从右往左排时的左边、否则右边
    private var lineAlignment: NSTextAlignment {
        switch alignment {
        case .leading: .natural
        case .center: .center
        case .trailing: direction == .rightToLeft ? .left : .right
        }
    }

}

/// 带表情的文字：盯着这一页记下的图片尺寸，表情按已经知道的原图大小占位，加载完记下尺寸后按它重新排
private struct StickerSized: View {
    let text: RichTextView
    @ObservedObject var sizes: ImageSizes

    var body: some View {
        var text = text
        for case .sticker(let sticker) in text.spec.inlines {
            if let size = sizes[sticker.source] { text.spec.stickerSizes[sticker.source] = size }
        }
        return text
    }
}

extension Sticker {
    /// 要显示的图：视频表情用给苹果系统的视频
    fileprivate var source: String { appleVideo ?? url }
}

/// 拼一段文字要的全部输入，没变时不重新拼：重新拼会换掉文字，选中的字和嵌着的表情都要重来
private struct RichTextSpec: Equatable {
    let inlines: [Inline]
    let targets: [Int]
    let style: TextStyle
    let scale: CGFloat
    let textColor: UIColor
    let linkColor: UIColor
    let markColor: UIColor
    let codeFill: UIColor
    let userLinks: Bool
    var stickerSizes: [String: CGSize]
    let alignment: NSTextAlignment
}

/// 拼好的文字：要显示的字、每个可点的地方要做的事（按 `linkScheme` 地址里的位置）、行内代码（连同两边的空）在文字里的范围，
/// 和每个表情在文字里的位置、要显示的图
private struct BuiltText {
    let text: NSAttributedString
    let links: [ContentLink]
    let codeRanges: [NSRange]
    let stickers: [StickerSpot]
}

/// 文字里的一个表情：offset 是它在文字里的位置，source 是要显示的图，fallback 是它取不到或解不了时换上的静态图（视频表情才有）
private struct StickerSpot {
    let offset: Int
    let source: String
    let fallback: String?
}

/// 按字实际宽度排时多留的宽度：量宽度和真正排字用的不是同一套排版，差一点就可能多断出一行
private let hugSlack: CGFloat = 1

private struct RichTextView: UIViewRepresentable {
    var spec: RichTextSpec
    let maxLines: Int
    let clipsOverflow: Bool
    let selectable: Bool
    /// 按字实际占的宽度报大小，不撑满给的宽度
    let hugsWidth: Bool
    let context: ContentContext

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ContentTextView {
        // 不给文字容器时文字框用 TextKit 2
        let view = ContentTextView(frame: .zero, textContainer: nil)
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: ContentTextView, context: Context) {
        let coordinator = context.coordinator
        let content = self.context
        coordinator.open = { link, anchor in
            switch link {
            case .url(let url): content.openLink(url, anchor: anchor)
            case .user(let name): content.openUser?(nil, name, anchor)
            case .floor(let floor): content.openFloor(floor)
            }
        }
        view.onCopied = { content.toasts.show(.done(Clipboard.copied)) }
        view.isSelectable = selectable
        view.isUserInteractionEnabled = selectable
        // 选中文字的把手和底色跟着它：主色实心底上换成看得清的那种
        view.tintColor = (context.environment.onAccent ? Theme.onAccentSelectionHandle : Theme.primary).uiColor
        view.textContainer.maximumNumberOfLines = maxLines
        view.textContainer.lineBreakMode = maxLines == 0 ? .byWordWrapping : clipsOverflow ? .byClipping : .byTruncatingTail
        guard coordinator.shown != spec else { return }
        let built = spec.build()
        let load = context.environment.siteImage
        let imageSizes = content.imageSizes
        view.attributedText = built.text
        view.showStickers(built.stickers, load: { await load($0, nil) }, loaded: { imageSizes.record($0, $1) })
        view.codeRanges = built.codeRanges
        view.codeFill = spec.codeFill
        coordinator.links = built.links
        coordinator.shown = spec
        coordinator.measured = nil
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ContentTextView, context: Context) -> CGSize? {
        let width = proposal.width.flatMap { $0.isFinite ? max($0, 0) : nil } ?? .greatestFiniteMagnitude
        if let measured = context.coordinator.measured, measured.width == width { return measured.size }
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        var size = CGSize(width: ceil(min(fitted.width, width)), height: ceil(fitted.height))
        if hugsWidth, let used = usedWidth(uiView, within: width), used < size.width {
            size = CGSize(width: used, height: ceil(uiView.sizeThatFits(CGSize(width: used, height: .greatestFiniteMagnitude)).height))
        }
        context.coordinator.measured = (width, size)
        return size
    }

    /// 按 width 排时最长的那一行有多宽，多留一点免得换成别的宽度后断行变了；没有字时为 nil
    private func usedWidth(_ view: ContentTextView, within width: CGFloat) -> CGFloat? {
        guard let text = view.attributedText, text.length > 0 else { return nil }
        let bounds = text.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        return ceil(bounds.width) + hugSlack
    }

    /// 接管文字里的点击：可点的地方连同它在窗口里的位置交给 open；长按链接时系统自己的菜单不弹
    final class Coordinator: NSObject, UITextViewDelegate {
        var shown: RichTextSpec?
        var links: [ContentLink] = []
        var open: (ContentLink, CardAnchor?) -> Void = { _, _ in }
        /// 上一次按多宽量出的大小，文字没变时同样的宽度不再量
        var measured: (width: CGFloat, size: CGSize)?

        /// 点了文字里可点的地方就交给 open；别的情况（长按、预览）都不交给系统，系统自己的菜单不弹
        func textView(_ textView: UITextView, shouldInteractWith url: URL, in characterRange: NSRange, interaction: UITextItemInteraction) -> Bool {
            if interaction == .invokeDefaultAction, url.scheme == linkScheme,
               let index = Int(url.absoluteString.dropFirst(linkScheme.count + 1)), links.indices.contains(index) {
                open(links[index], textView.cardAnchor(for: characterRange))
            }
            return false
        }
    }
}

extension RichTextSpec {
    /// 拼出要显示的文字。表情先按已知的原图大小占位，还不知道时占最大的方块
    func build() -> BuiltText {
        let font = style.uiFont(scale: scale)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = style.lineSpacing(scale: scale)
        paragraph.alignment = alignment
        let base: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: textColor, .paragraphStyle: paragraph]
        let markFont = UIFont.systemFont(ofSize: markSize * scale, weight: .medium)
        let text = NSMutableAttributedString()
        var links: [ContentLink] = []
        var codeRanges: [NSRange] = []
        var stickers: [StickerSpot] = []

        func append(_ string: String, _ attributes: [NSAttributedString.Key: Any] = [:]) {
            text.append(NSAttributedString(string: string, attributes: base.merging(attributes) { $1 }))
        }
        func link(_ target: ContentLink) -> [NSAttributedString.Key: Any] {
            links.append(target)
            guard let url = URL(string: "\(linkScheme):\(links.count - 1)") else { return [:] }
            return [.link: url, .foregroundColor: linkColor]
        }

        for floor in targets {
            append("→ #\(floor)", link(.floor(floor)).merging([.font: markFont, .shownOnly: true]) { $1 })
            append("  ", [.shownOnly: true])
        }
        for inline in inlines {
            switch inline {
            case .text(let run):
                let runFont = runFont(run, base: font)
                if run.code {
                    let start = text.length
                    append(inlineCodePad, [.shownOnly: true])
                    append(run.text, runAttributes(run, font: runFont))
                    append(inlineCodePad, [.shownOnly: true])
                    codeRanges.append(NSRange(location: start, length: text.length - start))
                } else {
                    append(run.text, runAttributes(run, font: runFont))
                }
            case .link(let shown, let url):
                append(shown, link(.url(url)))
            case .mention(let name):
                append("@\(name)", userLinks ? link(.user(name: name)) : [.foregroundColor: linkColor])
            case .floorLink(let floor):
                append("#\(floor)", link(.floor(floor)))
            case .replyMark(let floor):
                append("↩ #\(floor) ", [.font: UIFont.systemFont(ofSize: markSize * scale), .foregroundColor: markColor, .shownOnly: true])
            case .reply(let target):
                append("@\(target.name) #\(target.floor)", [.foregroundColor: linkColor])
            case .sticker(let sticker):
                let attachment = StickerAttachment(copyText: sticker.text, size: stickerSize(stickerSizes[sticker.source]), font: font)
                stickers.append(StickerSpot(offset: text.length, source: sticker.source, fallback: sticker.still))
                text.append(NSAttributedString(attachment: attachment))
                text.addAttributes(base, range: NSRange(location: text.length - 1, length: 1))
            case .lineBreak:
                append("\n")
            }
        }
        return BuiltText(text: text, links: links, codeRanges: codeRanges, stickers: stickers)
    }

    /// 一段文字的字体：加粗、斜体，行内代码换等宽字体、小一号
    private func runFont(_ run: InlineText, base: UIFont) -> UIFont {
        let size = run.code ? base.pointSize * inlineCodeScale : base.pointSize
        let weight = run.bold ? UIFont.Weight.bold : style.weight.uiFontWeight
        let font = run.code ? UIFont.monospacedSystemFont(ofSize: size, weight: weight) : UIFont.systemFont(ofSize: size, weight: weight)
        guard run.italic, let italic = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.traitItalic)) else { return font }
        return UIFont(descriptor: italic, size: size)
    }

    private func runAttributes(_ run: InlineText, font: UIFont) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        if run.strike { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        return attributes
    }

    /// 表情显示多大：原图的大小，最长的一边超过 `stickerMax` 时按比例缩小；还不知道原图大小时先占最大的方块
    private func stickerSize(_ natural: CGSize?) -> CGSize {
        guard let natural, natural.width > 0, natural.height > 0 else { return CGSize(width: stickerMax, height: stickerMax) }
        let scale = min(1, stickerMax / max(natural.width, natural.height))
        return CGSize(width: natural.width * scale, height: natural.height * scale)
    }
}

/// 正文的一段文字：能选字，不能编辑，不自己滚动；复制时表情换回短代码、只为显示加的字去掉，再交给 onCopied 提示。
/// 行内代码的底画在文字后面的一层上；表情在文字里只占位置，由这里在排好的位置上摆表情的视图，放在文字和选中底色的下面
private final class ContentTextView: UITextView {
    var onCopied: (() -> Void)?
    var codeRanges: [NSRange] = [] {
        didSet { setNeedsLayout() }
    }
    var codeFill: UIColor = .clear {
        didSet { codeLayer.fillColor = codeFill.cgColor }
    }
    private let codeLayer = CAShapeLayer()
    /// 摆在表情位置上的视图，按表情在文字里的位置记
    private var stickerViews: [Int: StickerView] = [:]

    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        isEditable = false
        isScrollEnabled = false
        // 文字框也是能滚的视图：屏幕上不止一个滚动视图响应点状态栏时，系统哪个都不滚，帖子列表就回不到顶部
        scrollsToTop = false
        backgroundColor = .clear
        textContainerInset = .zero
        self.textContainer.lineFragmentPadding = 0
        linkTextAttributes = [:]
        textDragInteraction?.isEnabled = false
        layer.insertSublayer(codeLayer, at: 0)
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        codeLayer.frame = bounds
        codeLayer.path = codePath()
        placeStickers()
    }

    override func copy(_ sender: Any?) {
        let range = selectedRange
        guard range.length > 0, let text = attributedText else { return }
        UIPasteboard.general.string = Self.copied(text, range)
        onCopied?()
    }

    /// 换上新文字里的表情：同一个位置还是同一张图的视图留着接着用，已经取到的图不用重取
    func showStickers(
        _ spots: [StickerSpot],
        load: @escaping @MainActor @Sendable (String) async -> LoadedImage?,
        loaded: @escaping @MainActor @Sendable (String, CGSize) -> Void
    ) {
        var kept: [Int: StickerView] = [:]
        for spot in spots {
            if let view = stickerViews.removeValue(forKey: spot.offset), view.source == spot.source {
                kept[spot.offset] = view
            } else {
                let view = StickerView(source: spot.source, fallback: spot.fallback, load: load, loaded: loaded)
                insertSubview(view, at: 0)
                kept[spot.offset] = view
            }
        }
        for view in stickerViews.values { view.removeFromSuperview() }
        stickerViews = kept
        setNeedsLayout()
    }

    /// 把表情的视图摆到排版留给它的位置上
    private func placeStickers() {
        guard !stickerViews.isEmpty, let layout = textLayoutManager, let content = layout.textContentManager else { return }
        let documentStart = layout.documentRange.location
        for (offset, view) in stickerViews {
            guard let location = content.location(documentStart, offsetBy: offset) else {
                view.isHidden = true
                continue
            }
            layout.ensureLayout(for: NSTextRange(location: location))
            let fragment = layout.textLayoutFragment(for: location)
            let frame = fragment?.frameForTextAttachment(at: location) ?? .zero
            view.isHidden = frame.isEmpty
            if let fragment, !frame.isEmpty {
                view.frame = frame.offsetBy(dx: fragment.layoutFragmentFrame.minX, dy: fragment.layoutFragmentFrame.minY)
            }
        }
    }

    /// 选中的这段复制出来是什么：只为显示加的字去掉，表情写成它的短代码
    private static func copied(_ text: NSAttributedString, _ range: NSRange) -> String {
        var result = ""
        let string = text.string as NSString
        text.enumerateAttributes(in: range) { attributes, part, _ in
            if attributes[.shownOnly] != nil { return }
            if let sticker = attributes[.attachment] as? StickerAttachment {
                result += sticker.copyText
            } else {
                result += string.substring(with: part)
            }
        }
        return result
    }

    /// 行内代码的底：每一行各画一段圆角矩形，一行字那么高、比它上下各窄一点
    private func codePath() -> CGPath? {
        guard !codeRanges.isEmpty, let layout = textLayoutManager, let content = layout.textContentManager else { return nil }
        let path = CGMutablePath()
        let documentStart = layout.documentRange.location
        for range in codeRanges {
            guard let start = content.location(documentStart, offsetBy: range.location),
                  let end = content.location(start, offsetBy: range.length),
                  let textRange = NSTextRange(location: start, end: end) else { continue }
            layout.enumerateTextSegments(in: textRange, type: .standard, options: .rangeNotRequired) { _, frame, _, _ in
                let rect = frame.insetBy(dx: 0, dy: inlineCodeLineInset)
                if rect.width > 0, rect.height > 0 {
                    path.addRoundedRect(in: rect, cornerWidth: inlineCodeRadius, cornerHeight: inlineCodeRadius)
                }
                return true
            }
        }
        return path
    }
}

/// 文字里表情占的位置：size 那么大，和一行字的中线对齐，自己什么也不画（表情由 `ContentTextView` 摆视图显示）；复制时写成 copyText
nonisolated private final class StickerAttachment: NSTextAttachment {
    let copyText: String

    init(copyText: String, size: CGSize, font: UIFont) {
        self.copyText = copyText
        super.init(data: nil, ofType: nil)
        allowsTextAttachmentView = false
        image = UIImage()
        let center = (font.ascender + font.descender) / 2
        bounds = CGRect(x: 0, y: center - size.height / 2, width: size.width, height: size.height)
    }

    required init?(coder: NSCoder) {
        nil
    }
}

/// 文字里的一个表情：放进窗口时取图，source 取不到或解不了时换成 fallback，取到后按 source 报告原图大小，离开窗口时停下没取完的；动图会动
private final class StickerView: AnimatedImageView {
    let source: String
    private let fallback: String?
    private let load: @MainActor @Sendable (String) async -> LoadedImage?
    private let loaded: @MainActor @Sendable (String, CGSize) -> Void
    private var loading: Task<Void, Never>?

    init(
        source: String,
        fallback: String?,
        load: @escaping @MainActor @Sendable (String) async -> LoadedImage?,
        loaded: @escaping @MainActor @Sendable (String, CGSize) -> Void
    ) {
        self.source = source
        self.fallback = fallback
        self.load = load
        self.loaded = loaded
        super.init(frame: .zero)
        contentMode = .scaleAspectFit
        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else {
            loading?.cancel()
            loading = nil
            return
        }
        guard picture == nil, loading == nil else { return }
        loading = Task { [weak self, source, fallback, load, loaded] in
            var picture = await load(source)
            if picture == nil, let fallback { picture = await load(fallback) }
            guard let self, !Task.isCancelled else { return }
            loading = nil
            guard let picture else { return }
            self.picture = picture
            loaded(source, picture.still.size)
        }
    }
}
