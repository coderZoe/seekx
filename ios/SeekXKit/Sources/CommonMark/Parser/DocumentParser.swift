/// 照 commonmark-java 的 DocumentParser：一行行读入，先决定每行属于哪些块、开始哪些新块，最后解析各块的行内内容
final class DocumentParser: ParserState {
    /// 内置的几种块，排在扩展的后面，按这个顺序试
    static let coreFactories: [BlockParserFactory] = [
        BlockQuoteParser.Factory(),
        HeadingParser.Factory(),
        FencedCodeBlockParser.Factory(),
        HtmlBlockParser.Factory(),
        ThematicBreakParser.Factory(),
        ListBlockParser.Factory(),
        IndentedCodeBlockParser.Factory(),
    ]

    private(set) var line = SourceLine([])
    private(set) var index = 0
    private(set) var column = 0
    private var columnIsInTab = false
    private var nextNonSpace = 0
    private var nextNonSpaceColumn = 0
    private(set) var indent = 0
    private(set) var isBlank = false

    private let blockParserFactories: [BlockParserFactory]
    private let delimiterProcessors: [DelimiterProcessor]
    private let documentBlockParser = DocumentBlockParser()
    private var definitions = Definitions()
    private var openBlockParsers: [OpenBlockParser] = []
    private var allBlockParsers: [BlockParser] = []

    init(blockParserFactories: [BlockParserFactory], delimiterProcessors: [DelimiterProcessor]) {
        self.blockParserFactories = blockParserFactories
        self.delimiterProcessors = delimiterProcessors
        openBlockParsers.append(OpenBlockParser(documentBlockParser))
    }

    var nextNonSpaceIndex: Int { nextNonSpace }

    var activeBlockParser: BlockParser { openBlockParsers[openBlockParsers.count - 1].blockParser }

    func parse(_ input: String) -> Document {
        let chars = input.chars
        var lineStart = 0
        while let lineBreak = Characters.findLineBreak(in: chars, from: lineStart) {
            parseLine(Array(chars[lineStart..<lineBreak]))
            if lineBreak + 1 < chars.count && chars[lineBreak] == .ascii("\r") && chars[lineBreak + 1] == .ascii("\n") {
                lineStart = lineBreak + 2
            } else {
                lineStart = lineBreak + 1
            }
        }
        if !chars.isEmpty && (lineStart == 0 || lineStart < chars.count) {
            parseLine(Array(chars[lineStart...]))
        }
        return finalizeAndProcess()
    }

    private func parseLine(_ content: Chars) {
        setLine(content)

        // 已经打开的块里，这一行还属于哪些（文档本身总是）
        var matches = 1
        for i in 1..<openBlockParsers.count {
            let blockParser = openBlockParsers[i].blockParser
            findNextNonSpace()
            guard let result = blockParser.tryContinue(self) else { break }
            if result.isFinalize {
                closeBlockParsers(openBlockParsers.count - i)
                return
            }
            if result.newIndex != -1 {
                setNewIndex(result.newIndex)
            } else if result.newColumn != -1 {
                setNewColumn(result.newColumn)
            }
            matches += 1
        }

        var unmatchedBlocks = openBlockParsers.count - matches
        var blockParser = openBlockParsers[matches - 1].blockParser
        var startedNewBlock = false

        // 段落和能装别的块的，试着在里面开始新块
        var tryBlockStarts = blockParser.block is Paragraph || blockParser.isContainer
        while tryBlockStarts {
            findNextNonSpace()

            // 空行和字母开头的行不会开始新块，省得一个个去试
            if isBlank || (indent < Parsing.codeBlockIndent && Characters.isLetter(line.content, at: nextNonSpace)) {
                setNewIndex(nextNonSpace)
                break
            }

            guard let blockStart = findBlockStart(blockParser) else {
                setNewIndex(nextNonSpace)
                break
            }

            startedNewBlock = true
            if unmatchedBlocks > 0 {
                closeBlockParsers(unmatchedBlocks)
                unmatchedBlocks = 0
            }
            if blockStart.newIndex != -1 {
                setNewIndex(blockStart.newIndex)
            } else if blockStart.newColumn != -1 {
                setNewColumn(blockStart.newColumn)
            }
            if blockStart.replacedParagraphLines > 0, let paragraph = activeBlockParser as? ParagraphParser {
                // 剩下的行还是段落，留在新块前面；拿走的段落里写的链接定义照样算数
                paragraph.removeLines(blockStart.replacedParagraphLines)
                closeBlockParsers(1)
            }
            for newBlockParser in blockStart.blockParsers {
                addChild(OpenBlockParser(newBlockParser))
                blockParser = newBlockParser
                tryBlockStarts = newBlockParser.isContainer
            }
        }

        // 没有开始新块、这一行不空、最里面的块收得下没有前缀的行时，接在它后面（比如段落的续行）
        if !startedNewBlock && !isBlank && activeBlockParser.canHaveLazyContinuationLines {
            addLine()
        } else {
            if unmatchedBlocks > 0 {
                closeBlockParsers(unmatchedBlocks)
            }
            if !blockParser.isContainer {
                addLine()
            } else if !isBlank {
                // 装块的块里来了不空的一行，开一个段落
                addChild(OpenBlockParser(ParagraphParser()))
                addLine()
            }
        }
    }

    private func setLine(_ content: Chars) {
        index = 0
        column = 0
        columnIsInTab = false
        // 输入里的 \0 换成替换字符
        line = SourceLine(content.contains(0) ? content.map { $0 == 0 ? 0xFFFD : $0 } : content)
    }

    private func findNextNonSpace() {
        var i = index
        var cols = column
        isBlank = true
        let content = line.content
        while i < content.count {
            let c = content[i]
            if c == .ascii(" ") {
                i += 1
                cols += 1
                continue
            }
            if c == .ascii("\t") {
                i += 1
                cols += 4 - (cols % 4)
                continue
            }
            isBlank = false
            break
        }
        nextNonSpace = i
        nextNonSpaceColumn = cols
        indent = nextNonSpaceColumn - column
    }

    private func setNewIndex(_ newIndex: Int) {
        // 没往前走时，停在制表符中间的照样停着
        guard newIndex != index else { return }
        if newIndex >= nextNonSpace {
            // 已经算过到 nextNonSpace 的列
            index = nextNonSpace
            column = nextNonSpaceColumn
        }
        let length = line.content.count
        while index < newIndex && index != length {
            advance()
        }
        // 按码元前进时不会停在制表符的中间
        columnIsInTab = false
    }

    private func setNewColumn(_ newColumn: Int) {
        if newColumn >= nextNonSpaceColumn {
            index = nextNonSpace
            column = nextNonSpaceColumn
        }
        let length = line.content.count
        while column < newColumn && index != length {
            advance()
        }
        if column > newColumn {
            // 停在了制表符中间：退回到它，剩下的列在 addLine 时补成空格
            index -= 1
            column = newColumn
            columnIsInTab = true
        } else {
            columnIsInTab = false
        }
    }

    private func advance() {
        let c = line.content[index]
        index += 1
        if c == .ascii("\t") {
            column += Parsing.columnsToNextTabStop(column)
        } else {
            column += 1
        }
    }

    /// 把这一行剩下的部分交给最里面的块
    private func addLine() {
        let content: Chars
        if columnIsInTab {
            let rest = line.content[(index + 1)...]
            content = Chars(repeating: .ascii(" "), count: Parsing.columnsToNextTabStop(column)) + rest
        } else if index == 0 {
            content = line.content
        } else {
            content = Array(line.content[index...])
        }
        activeBlockParser.addLine(SourceLine(content))
    }

    private func findBlockStart(_ blockParser: BlockParser) -> BlockStart? {
        // 文档本身不算
        guard openBlockParsers.count <= Parsing.maxOpenBlocks else { return nil }
        let matched = MatchedBlockParserImpl(matchedBlockParser: blockParser)
        for factory in blockParserFactories {
            if let start = factory.tryStart(self, matched) {
                return start
            }
        }
        return nil
    }

    private func processInlines() {
        let inlineParser = InlineParserImpl(delimiterProcessors: delimiterProcessors, definitions: definitions)
        for blockParser in allBlockParsers {
            blockParser.parseInlines(inlineParser)
        }
    }

    /// 加一个子块，最里面的块装不下它时先把这些块结束
    private func addChild(_ openBlockParser: OpenBlockParser) {
        while !activeBlockParser.canContain(openBlockParser.blockParser.block) {
            closeBlockParsers(1)
        }
        activeBlockParser.block.appendChild(openBlockParser.blockParser.block)
        openBlockParsers.append(openBlockParser)
    }

    private func deactivateBlockParser() -> OpenBlockParser {
        openBlockParsers.removeLast()
    }

    private func finalizeAndProcess() -> Document {
        closeBlockParsers(openBlockParsers.count)
        processInlines()
        return documentBlockParser.document
    }

    private func closeBlockParsers(_ count: Int) {
        for _ in 0..<count {
            let blockParser = deactivateBlockParser().blockParser
            addDefinitions(from: blockParser)
            blockParser.closeBlock()
            allBlockParsers.append(blockParser)
        }
    }

    private func addDefinitions(from blockParser: BlockParser) {
        definitions.addAll(blockParser.definitions)
    }

    private struct MatchedBlockParserImpl: MatchedBlockParser {
        let matchedBlockParser: BlockParser

        var paragraphLines: SourceLines {
            (matchedBlockParser as? ParagraphParser)?.paragraphLines ?? SourceLines()
        }
    }

    private struct OpenBlockParser {
        let blockParser: BlockParser

        init(_ blockParser: BlockParser) {
            self.blockParser = blockParser
        }
    }
}

/// 文档本身：装所有的块，每一行都属于它
final class DocumentBlockParser: BlockParser {
    let document = Document()

    var block: Block { document }
    var isContainer: Bool { true }
    func canContain(_ childBlock: Block) -> Bool { true }
    func tryContinue(_ state: ParserState) -> BlockContinue? { .atIndex(state.index) }
}

/// 文档里的链接定义，同一个标签以先写的为准
struct Definitions {
    private var byLabel: [String: LinkReferenceDefinition] = [:]

    mutating func addAll(_ definitions: [LinkReferenceDefinition]) {
        for definition in definitions {
            let label = Escaping.normalizeLabelContent(definition.label)
            if byLabel[label] == nil {
                byLabel[label] = definition
            }
        }
    }

    func definition(_ label: String) -> LinkReferenceDefinition? {
        byLabel[Escaping.normalizeLabelContent(label)]
    }
}

enum Parsing {
    /// 缩进这么多列以上是代码块
    static let codeBlockIndent = 4

    /// 最多几个块一个套一个地开着，满了以后新的开头当成文字；转网页时一层层往里走，没有上限栈会放不下
    static let maxOpenBlocks = 100

    /// 行内内容（强调、图片）最多套几层，满了以后的标记当成文字，原因同上
    static let maxInlineNesting = 100

    static func columnsToNextTabStop(_ column: Int) -> Int { 4 - (column % 4) }
}
