let opFloor = 0
let terminalLanguage = "ansi"

/// 正文的块级内容，每块在列表里单独一行
public indirect enum Block: Hashable, Sendable {
    case paragraph([Inline])
    case heading(level: Int, inlines: [Inline])
    /// 列表，start 是有序列表第一项的序号（站点照正文写的给，隔开以后接着写的列表不从 1 开始），无序列表为 nil
    case bullets(start: Int?, items: [[Block]])
    case quote([Block])
    /// "引用"按钮生成的引用块
    case floorQuote(FloorQuote)
    case code(CodeBlock)
    case image(url: String, alt: String)
    case table(rows: [[TableCell]])
    case tabs([ContentTab])
    /// 提示块（`> [!note]` 这种写法）
    case alert(Alert)
    /// 折叠块（`::: details 标题` 这种写法），点标题展开；open 是一开始是不是展开的
    case details(summary: String, open: Bool, blocks: [Block])
    case divider
    /// 站点的投票，正文里只有投票编号，内容要另外取
    case vote(id: Int)
    /// 收款码，正文里写着收款人、数额这些，付款情况要另外查
    case receive(ReceiveCode)
}

/// "引用"按钮生成的引用块，time 是站点写入的文字，格式取决于引用者的浏览器语言
public struct FloorQuote: Hashable, Sendable {
    public let floor: Int
    public let name: String
    public let time: String
    public let blocks: [Block]
    /// 卡片里显示的原文，各块首尾相接
    public let preview: [Inline]

    init(floor: Int, name: String, time: String, blocks: [Block]) {
        self.floor = floor
        self.name = name
        self.time = time
        self.blocks = blocks
        preview = blocks.flatInlines()
    }
}

public struct CodeBlock: Hashable, Sendable {
    public let language: String?
    public let runs: [CodeRun]

    /// 内容是终端输出，带颜色控制符
    public var terminal: Bool { language == terminalLanguage }
}

/// 提示块：title 是站点写在块上的标题，作者没写时是类型的英文名；fold 是能不能折叠、一开始展开还是收起
public struct Alert: Hashable, Sendable {
    public let kind: AlertKind
    public let title: String
    public let fold: AlertFold
    public let blocks: [Block]
}

public struct ContentTab: Hashable, Sendable {
    public let title: String
    public let blocks: [Block]
}

/// 提示块的五种类型，key 是写法 `[!key]` 里的那个词，也是站点 HTML 里类名的后缀；title 是作者没写标题时站点显示的标题
public enum AlertKind: String, Hashable, Sendable, CaseIterable {
    case note, tip, important, warning, caution

    public var key: String { rawValue }

    public var title: String {
        switch self {
        case .note: "Note"
        case .tip: "Tip"
        case .important: "Important"
        case .warning: "Warning"
        case .caution: "Caution"
        }
    }
}

/// 提示块能不能折叠：fixed 不能；open 能折叠、一开始展开（写法里类型后面带 +）；closed 一开始收起（带 −）
public enum AlertFold: Hashable, Sendable {
    case fixed, open, closed
}

public struct TableCell: Hashable, Sendable {
    public let blocks: [Block]
    public let header: Bool
}

/// 一段代码文字：终端输出的颜色和样式来自控制符；别的代码里 token 是站点标出来的词的种类（`CodeHighlight`），没标的为 nil
public struct CodeRun: Hashable, Sendable {
    public var text: String
    public var rgb: Int?
    public var background: Int?
    public var bold = false
    public var italic = false
    public var underline = false
    public var token: CodeToken?
}

/// 段落内的内容
public enum Inline: Hashable, Sendable {
    case text(InlineText)
    case link(text: String, url: String)
    case mention(name: String)
    case floorLink(floor: Int)
    /// 引用块里的原文开头的回复标记
    case replyMark(floor: Int)
    /// 预览里正文的回复标记（"回复"按钮写的 @名字 #楼层），和编辑框里一样显示成回复标签；帖子里的回复标记按 `ReplySection` 分段，没有这个
    case reply(ReplyTarget)
    case sticker(Sticker)
    case lineBreak

    /// 只有文字、不带样式的一段
    static func plain(_ text: String) -> Inline { .text(InlineText(text)) }
}

public struct InlineText: Hashable, Sendable {
    public var text: String
    public var bold = false
    public var italic = false
    public var strike = false
    public var code = false

    public init(_ text: String, bold: Bool = false, italic: Bool = false, strike: Bool = false, code: Bool = false) {
        self.text = text
        self.bold = bold
        self.italic = italic
        self.strike = strike
        self.code = code
    }
}

/// 表情：url 也可能是带透明背景的视频，still 是它的静态图；code 是它在站点编辑器里的短代码，认不出是哪个表情时为 nil
public struct Sticker: Hashable, Sendable {
    public let url: String
    public let code: String?
    public var still: String?

    public init(url: String, code: String?, still: String? = nil) {
        self.url = url
        self.code = code
        self.still = still
    }

    /// 复制出来和纯文字里写成什么：短代码，认不出时写成"[表情]"
    public var text: String { code ?? unknownStickerText }

    /// 视频表情给苹果系统的视频：网页给 Safari 播放的同名 mov（HEVC，带透明背景）；不是视频表情时为 nil
    public var appleVideo: String? { still == nil ? nil : Stickers.appleVideo(url) }
}

public struct ReplyTarget: Hashable, Sendable {
    public let floor: Int
    public let name: String
}

/// 正文的一段，targets 是这段话前面的回复标记指向的楼层
public struct ReplySection: Hashable, Sendable {
    public let targets: [ReplyTarget]
    public let blocks: [Block]
    /// 要显示出来的目标，回复楼主不显示
    public let shownTargets: [ReplyTarget]

    init(targets: [ReplyTarget], blocks: [Block]) {
        self.targets = targets
        self.blocks = blocks
        shownTargets = targets.filter { $0.floor != opFloor }
    }
}

/// 这几段里评论者自己写的块，不含引用别的楼层和普通引用
extension [ReplySection] {
    func ownBlocks() -> [Block] {
        flatMap(\.blocks).filter {
            switch $0 {
            case .floorQuote, .quote: false
            default: true
            }
        }
    }
}

/// 一层楼的正文，按回复标记分段
public struct CommentBody: Hashable, Sendable {
    public let sections: [ReplySection]
    /// 分别对不同楼层说了不同的话，这时每段要各自标出是对哪层说的
    public let interleaved: Bool
    public let replyTargets: [ReplyTarget]
    public let quotedFloors: [Int]
    /// 这层正文里的图片，按阅读顺序，不含表情。引用别的楼层的卡片里只显示文字，里面的图不算
    public let images: [ImageRef]

    public struct ImageRef: Hashable, Sendable {
        public let url: String
        public let alt: String
    }

    init(sections: [ReplySection]) {
        self.sections = sections
        interleaved = sections.filter { !$0.targets.isEmpty && !$0.blocks.isEmpty }.count > 1
        replyTargets = sections.flatMap(\.shownTargets).uniqued(by: \.floor)
        let blocks = sections.flatMap(\.blocks)
        quotedFloors = blocks.compactMap {
            if case .floorQuote(let quote) = $0 { return quote.floor }
            return nil
        }
        images = blocks.flatMap { $0.images() }
    }
}

extension Block {
    fileprivate func images() -> [CommentBody.ImageRef] {
        switch self {
        case .image(let url, let alt): [CommentBody.ImageRef(url: url, alt: alt)]
        case .quote(let blocks): blocks.flatMap { $0.images() }
        case .bullets(_, let items): items.joined().flatMap { $0.images() }
        case .table(let rows): rows.joined().flatMap { cell in cell.blocks.flatMap { $0.images() } }
        case .tabs(let tabs): tabs.flatMap { tab in tab.blocks.flatMap { $0.images() } }
        case .alert(let alert): alert.blocks.flatMap { $0.images() }
        case .details(_, _, let blocks): blocks.flatMap { $0.images() }
        case .paragraph, .heading, .floorQuote, .code, .divider, .vote, .receive: []
        }
    }

    /// 一块里的文字：表情、链接这些行内内容照样留着，代码、图片、投票写成文字，没有字时为空
    func inlineText() -> [Inline] {
        switch self {
        case .paragraph(let inlines): inlines
        case .heading(_, let inlines): inlines
        case .bullets(_, let items): items.map { $0.flatInlines() }.joinedLines()
        case .quote(let blocks): blocks.flatInlines()
        case .floorQuote(let quote): quote.blocks.flatInlines()
        case .code(let code): textOf(code.runs.map(\.text).joined())
        case .image: textOf("[图片]")
        case .table(let rows): rows.map { row in row.map { $0.blocks.flatInlines() }.joined(with: .plain(" ")) }.joinedLines()
        case .tabs(let tabs): tabs.map { $0.blocks.flatInlines() }.joinedLines()
        case .alert(let alert): [textOf(alert.title), alert.blocks.flatInlines()].joinedLines()
        case .details(let summary, _, let blocks): [textOf(summary), blocks.flatInlines()].joinedLines()
        case .divider: []
        case .vote: textOf("[投票]")
        case .receive: textOf("[收款码]")
        }
    }
}

/// 认不出的表情在文字里写成什么
let unknownStickerText = "[表情]"

extension [Block] {
    /// 几块内容的纯文字，表情写成短代码
    func plainText() -> String { flatInlines().plainText() }

    /// 几块内容首尾相接成一段行内内容，块和块之间换行
    func flatInlines() -> [Inline] { map { $0.inlineText() }.joinedLines() }
}

extension [Inline] {
    /// 一段行内内容的纯文字，表情写成短代码
    func plainText() -> String { joinedText().trimmed }

    fileprivate func joinedText() -> String {
        map { inline in
            switch inline {
            case .text(let text): text.text
            case .link(let text, _): text
            case .mention(let name): "@\(name)"
            case .floorLink(let floor): "#\(floor)"
            case .replyMark: ""
            case .reply(let target): "@\(target.name) #\(target.floor)"
            case .sticker(let sticker): sticker.text
            case .lineBreak: "\n"
            }
        }.joined()
    }

    /// 去掉开头的空白，第一段文字开头的空白也去掉
    func trimLeadingBlank() -> [Inline] {
        var content = Array(drop(while: \.isBlank))
        if case .text(var text) = content.first {
            text.text = text.text.trimmedStart
            content[0] = .text(text)
        }
        return content
    }
}

extension Inline {
    var isBlank: Bool {
        switch self {
        case .lineBreak: true
        case .text(let text): text.text.isBlank
        default: false
        }
    }
}

extension [[Inline]] {
    /// 几行内容一行接一行，空的行去掉
    fileprivate func joinedLines() -> [Inline] { filter { !$0.isEmpty }.joined(with: .lineBreak) }

    fileprivate func joined(with gap: Inline) -> [Inline] {
        enumerated().flatMap { index, part in index == 0 ? part : [gap] + part }
    }
}

private func textOf(_ text: String) -> [Inline] { text.isEmpty ? [] : [.plain(text)] }
