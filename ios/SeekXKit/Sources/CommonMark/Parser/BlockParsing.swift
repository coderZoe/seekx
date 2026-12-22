/// 一个块的解析器：一行行接收属于这个块的输入，最后把行内内容交给 [InlineParser]
public protocol BlockParser: AnyObject {
    /// 能不能装别的块，比如引用和列表项
    var isContainer: Bool { get }
    /// 没有前缀的下一行能不能接着算进来，比如段落
    var canHaveLazyContinuationLines: Bool { get }
    func canContain(_ childBlock: Block) -> Bool
    var block: Block { get }
    /// 新的一行还属不属于这个块，属于时从哪里接着读；nil 是不属于
    func tryContinue(_ state: ParserState) -> BlockContinue?
    func addLine(_ line: SourceLine)
    /// 这个块里写的链接定义
    var definitions: [LinkReferenceDefinition] { get }
    func closeBlock()
    func parseInlines(_ inlineParser: InlineParser)
}

extension BlockParser {
    public var isContainer: Bool { false }
    public var canHaveLazyContinuationLines: Bool { false }
    public func canContain(_ childBlock: Block) -> Bool { false }
    public func addLine(_ line: SourceLine) {}
    public var definitions: [LinkReferenceDefinition] { [] }
    public func closeBlock() {}
    public func parseInlines(_ inlineParser: InlineParser) {}
}

/// 在一行的某处试着开始一种块
public protocol BlockParserFactory: Sendable {
    /// 能开始时给出新块的解析器，不能时为 nil
    func tryStart(_ state: ParserState, _ matched: MatchedBlockParser) -> BlockStart?
}

/// 解析到当前这一行的状态
public protocol ParserState: AnyObject {
    var line: SourceLine { get }
    /// 读到这一行的第几个码元
    var index: Int { get }
    /// 从 index 往后第一个不是空格和制表符的码元
    var nextNonSpaceIndex: Int { get }
    /// 读到第几列，制表符按 4 列对齐
    var column: Int { get }
    /// 从 column 到 nextNonSpaceIndex 有几列
    var indent: Int { get }
    var isBlank: Bool { get }
    var activeBlockParser: BlockParser { get }
}

/// 这一行已经对上的最里面那个块
public protocol MatchedBlockParser {
    var matchedBlockParser: BlockParser { get }
    /// 对上的是段落时它已有的行，不是段落时为空
    var paragraphLines: SourceLines { get }
}

/// 开始新块：新块的解析器，以及接着从哪里读
public final class BlockStart {
    let blockParsers: [BlockParser]
    private(set) var newIndex = -1
    private(set) var newColumn = -1
    private(set) var replacedParagraphLines = 0

    private init(_ blockParsers: [BlockParser]) {
        self.blockParsers = blockParsers
    }

    public static func of(_ blockParsers: BlockParser...) -> BlockStart {
        BlockStart(blockParsers)
    }

    public func atIndex(_ newIndex: Int) -> BlockStart {
        self.newIndex = newIndex
        return self
    }

    public func atColumn(_ newColumn: Int) -> BlockStart {
        self.newColumn = newColumn
        return self
    }

    /// 新块拿走现在这个段落的最后几行，比如段落下面一行 === 把它变成标题，表格拿走最后一行当表头
    public func replaceParagraphLines(_ lines: Int) -> BlockStart {
        replacedParagraphLines = lines
        return self
    }
}

/// 新的一行属于这个块：接着从哪里读，或者这一行把它结束了
public struct BlockContinue {
    let newIndex: Int
    let newColumn: Int
    let isFinalize: Bool

    public static func atIndex(_ newIndex: Int) -> BlockContinue {
        BlockContinue(newIndex: newIndex, newColumn: -1, isFinalize: false)
    }

    public static func atColumn(_ newColumn: Int) -> BlockContinue {
        BlockContinue(newIndex: -1, newColumn: newColumn, isFinalize: false)
    }

    /// 这一行是块的收尾，块到此结束
    public static var finished: BlockContinue {
        BlockContinue(newIndex: -1, newColumn: -1, isFinalize: true)
    }
}

/// 把几行文字解析成行内节点，挂到 block 下面
public protocol InlineParser {
    func parse(_ lines: SourceLines, into block: Node)
}
