// 照 commonmark-java 内置的几种块：段落、引用、标题、分隔线、代码块、网页块、列表

final class ParagraphParser: BlockParser {
    private let paragraph = Paragraph()
    private let linkReferenceDefinitionParser = LinkReferenceDefinitionParser()

    var block: Block { paragraph }
    var canHaveLazyContinuationLines: Bool { true }

    func tryContinue(_ state: ParserState) -> BlockContinue? {
        state.isBlank ? nil : .atIndex(state.index)
    }

    func addLine(_ line: SourceLine) {
        linkReferenceDefinitionParser.parse(line)
    }

    var definitions: [LinkReferenceDefinition] { linkReferenceDefinitionParser.definitions() }

    func closeBlock() {
        for definition in linkReferenceDefinitionParser.definitions() {
            paragraph.insertBefore(definition)
        }
        // 段落全是链接定义时不留空段落
        if linkReferenceDefinitionParser.paragraphLines.isEmpty {
            paragraph.unlink()
        }
    }

    func parseInlines(_ inlineParser: InlineParser) {
        let lines = linkReferenceDefinitionParser.paragraphLines
        if !lines.isEmpty {
            inlineParser.parse(lines, into: paragraph)
        }
    }

    var paragraphLines: SourceLines { linkReferenceDefinitionParser.paragraphLines }

    /// 去掉最后几行，它们归了别的块
    func removeLines(_ count: Int) {
        linkReferenceDefinitionParser.removeLines(count)
    }
}

final class BlockQuoteParser: BlockParser {
    private let quote = BlockQuote()

    var block: Block { quote }
    var isContainer: Bool { true }
    func canContain(_ childBlock: Block) -> Bool { true }

    func tryContinue(_ state: ParserState) -> BlockContinue? {
        let nextNonSpace = state.nextNonSpaceIndex
        guard Self.isMarker(state, nextNonSpace) else { return nil }
        var newColumn = state.column + state.indent + 1
        // > 后面的一个空格或制表符算在标记里
        if Characters.isSpaceOrTab(state.line.content, at: nextNonSpace + 1) {
            newColumn += 1
        }
        return .atColumn(newColumn)
    }

    private static func isMarker(_ state: ParserState, _ index: Int) -> Bool {
        let line = state.line.content
        return state.indent < Parsing.codeBlockIndent && index < line.count && line[index] == .ascii(">")
    }

    struct Factory: BlockParserFactory {
        func tryStart(_ state: ParserState, _ matched: MatchedBlockParser) -> BlockStart? {
            let nextNonSpace = state.nextNonSpaceIndex
            guard isMarker(state, nextNonSpace) else { return nil }
            var newColumn = state.column + state.indent + 1
            if Characters.isSpaceOrTab(state.line.content, at: nextNonSpace + 1) {
                newColumn += 1
            }
            return BlockStart.of(BlockQuoteParser()).atColumn(newColumn)
        }
    }
}

final class HeadingParser: BlockParser {
    private let heading: Heading
    private let content: SourceLines

    init(level: Int, content: SourceLines) {
        heading = Heading(level: level)
        self.content = content
    }

    var block: Block { heading }

    /// 标题只占一行
    func tryContinue(_ state: ParserState) -> BlockContinue? { nil }

    func parseInlines(_ inlineParser: InlineParser) {
        inlineParser.parse(content, into: heading)
    }

    struct Factory: BlockParserFactory {
        func tryStart(_ state: ParserState, _ matched: MatchedBlockParser) -> BlockStart? {
            guard state.indent < Parsing.codeBlockIndent else { return nil }
            let line = state.line
            let nextNonSpace = state.nextNonSpaceIndex
            if line.content[nextNonSpace] == .ascii("#"),
               let atxHeading = HeadingParser.atxHeading(line.substring(nextNonSpace, line.content.count)) {
                return BlockStart.of(atxHeading).atIndex(line.content.count)
            }
            let setextLevel = HeadingParser.setextHeadingLevel(line.content, nextNonSpace)
            if setextLevel > 0 {
                let paragraph = matched.paragraphLines
                if !paragraph.isEmpty {
                    return BlockStart.of(HeadingParser(level: setextLevel, content: paragraph))
                        .atIndex(line.content.count)
                        .replaceParagraphLines(paragraph.lines.count)
                }
            }
            return nil
        }
    }

    /// # 开头的标题，line 从 # 开始
    private static func atxHeading(_ line: SourceLine) -> HeadingParser? {
        let scanner = Scanner(SourceLines([line]))
        let level = scanner.matchMultiple(.ascii("#"))
        guard level >= 1 && level <= 6 else { return nil }
        guard scanner.hasNext() else { return HeadingParser(level: level, content: SourceLines()) }
        let next = scanner.peek()
        guard next == .ascii(" ") || next == .ascii("\t") else { return nil }

        scanner.whitespace()
        let start = scanner.position()
        var end = start
        var hashCanEnd = true
        while scanner.hasNext() {
            switch scanner.peek() {
            case .ascii("#"):
                if hashCanEnd {
                    scanner.matchMultiple(.ascii("#"))
                    let whitespace = scanner.whitespace()
                    // 后面还有字时，这串 # 是内容，不是收尾
                    if scanner.hasNext() {
                        end = scanner.position()
                    }
                    hashCanEnd = whitespace > 0
                } else {
                    scanner.next()
                    end = scanner.position()
                }
            case .ascii(" "), .ascii("\t"):
                hashCanEnd = true
                scanner.next()
            default:
                hashCanEnd = false
                scanner.next()
                end = scanner.position()
            }
        }
        let source = scanner.source(start, end)
        if source.chars.isEmpty {
            return HeadingParser(level: level, content: SourceLines())
        }
        return HeadingParser(level: level, content: source)
    }

    /// 段落下面一行全是 = 是一级标题，全是 - 是二级标题
    private static func setextHeadingLevel(_ line: Chars, _ index: Int) -> Int {
        switch line[index] {
        case .ascii("="): return isSetextHeadingRest(line, index + 1, .ascii("=")) ? 1 : 0
        case .ascii("-"): return isSetextHeadingRest(line, index + 1, .ascii("-")) ? 2 : 0
        default: return 0
        }
    }

    private static func isSetextHeadingRest(_ line: Chars, _ index: Int, _ marker: UInt16) -> Bool {
        let afterMarker = Characters.skip(marker, line, from: index, to: line.count)
        let afterSpace = Characters.skipSpaceTab(line, from: afterMarker, to: line.count)
        return afterSpace >= line.count
    }
}

final class ThematicBreakParser: BlockParser {
    private let thematicBreak = ThematicBreak()

    init(literal: String) {
        thematicBreak.literal = literal
    }

    var block: Block { thematicBreak }

    func tryContinue(_ state: ParserState) -> BlockContinue? { nil }

    struct Factory: BlockParserFactory {
        func tryStart(_ state: ParserState, _ matched: MatchedBlockParser) -> BlockStart? {
            guard state.indent < 4 else { return nil }
            let line = state.line.content
            guard ThematicBreakParser.isThematicBreak(line, state.nextNonSpaceIndex) else { return nil }
            let literal = String(chars: line[state.index...])
            return BlockStart.of(ThematicBreakParser(literal: literal)).atIndex(line.count)
        }
    }

    /// 三个以上同一种 - _ *，中间可以有空格
    private static func isThematicBreak(_ line: Chars, _ index: Int) -> Bool {
        var dashes = 0
        var underscores = 0
        var asterisks = 0
        for c in line[index...] {
            switch c {
            case .ascii("-"): dashes += 1
            case .ascii("_"): underscores += 1
            case .ascii("*"): asterisks += 1
            case .ascii(" "), .ascii("\t"): break
            default: return false
            }
        }
        return (dashes >= 3 && underscores == 0 && asterisks == 0)
            || (underscores >= 3 && dashes == 0 && asterisks == 0)
            || (asterisks >= 3 && dashes == 0 && underscores == 0)
    }
}

final class FencedCodeBlockParser: BlockParser {
    private let code = FencedCodeBlock()
    private let fenceChar: UInt16
    private let openingFenceLength: Int
    private var firstLine: String?
    private var otherLines = ""

    init(fenceChar: UInt16, fenceLength: Int, fenceIndent: Int) {
        self.fenceChar = fenceChar
        openingFenceLength = fenceLength
        code.fenceCharacter = String(chars: [fenceChar])
        code.openingFenceLength = fenceLength
        code.fenceIndent = fenceIndent
    }

    var block: Block { code }

    func tryContinue(_ state: ParserState) -> BlockContinue? {
        let nextNonSpace = state.nextNonSpaceIndex
        var newIndex = state.index
        let line = state.line.content
        if state.indent < Parsing.codeBlockIndent && nextNonSpace < line.count && tryClosing(line, nextNonSpace) {
            return .finished
        }
        // 去掉和开头的围栏一样多的缩进
        var i = code.fenceIndent
        while i > 0 && newIndex < line.count && line[newIndex] == .ascii(" ") {
            newIndex += 1
            i -= 1
        }
        return .atIndex(newIndex)
    }

    func addLine(_ line: SourceLine) {
        if firstLine == nil {
            firstLine = String(chars: line.content)
        } else {
            otherLines += String(chars: line.content)
            otherLines += "\n"
        }
    }

    func closeBlock() {
        // 第一行是围栏后面的说明（语言）
        code.info = Escaping.unescapeString((firstLine ?? "").trimmingSpacesAndControls)
        code.literal = otherLines
    }

    struct Factory: BlockParserFactory {
        func tryStart(_ state: ParserState, _ matched: MatchedBlockParser) -> BlockStart? {
            let indent = state.indent
            guard indent < Parsing.codeBlockIndent else { return nil }
            let nextNonSpace = state.nextNonSpaceIndex
            guard let parser = FencedCodeBlockParser.checkOpener(state.line.content, nextNonSpace, indent) else { return nil }
            return BlockStart.of(parser).atIndex(nextNonSpace + parser.openingFenceLength)
        }
    }

    private static func checkOpener(_ line: Chars, _ index: Int, _ indent: Int) -> FencedCodeBlockParser? {
        let backticks = Characters.skip(.ascii("`"), line, from: index, to: line.count) - index
        let tildes = Characters.skip(.ascii("~"), line, from: index, to: line.count) - index
        if backticks >= 3 {
            // ``` 开头的围栏，说明里不能再有 `
            if Characters.find(.ascii("`"), in: line, from: index + backticks) != nil { return nil }
            return FencedCodeBlockParser(fenceChar: .ascii("`"), fenceLength: backticks, fenceIndent: indent)
        }
        if tildes >= 3 {
            return FencedCodeBlockParser(fenceChar: .ascii("~"), fenceLength: tildes, fenceIndent: indent)
        }
        return nil
    }

    /// 收尾的围栏：同一种字符、不比开头短，后面只有空白
    private func tryClosing(_ line: Chars, _ index: Int) -> Bool {
        let fences = Characters.skip(fenceChar, line, from: index, to: line.count) - index
        guard fences >= openingFenceLength else { return false }
        let after = Characters.skipSpaceTab(line, from: index + fences, to: line.count)
        guard after == line.count else { return false }
        code.closingFenceLength = fences
        return true
    }
}

final class IndentedCodeBlockParser: BlockParser {
    private let code = IndentedCodeBlock()
    private var lines: [Chars] = []

    var block: Block { code }

    func tryContinue(_ state: ParserState) -> BlockContinue? {
        if state.indent >= Parsing.codeBlockIndent {
            return .atColumn(state.column + Parsing.codeBlockIndent)
        }
        if state.isBlank {
            return .atIndex(state.nextNonSpaceIndex)
        }
        return nil
    }

    func addLine(_ line: SourceLine) {
        lines.append(line.content)
    }

    func closeBlock() {
        // 去掉末尾的空行
        var lastNonBlank = lines.count - 1
        while lastNonBlank >= 0 && Characters.isBlank(lines[lastNonBlank]) {
            lastNonBlank -= 1
        }
        var literal = ""
        for i in 0..<(lastNonBlank + 1) {
            literal += String(chars: lines[i])
            literal += "\n"
        }
        code.literal = literal
    }

    struct Factory: BlockParserFactory {
        func tryStart(_ state: ParserState, _ matched: MatchedBlockParser) -> BlockStart? {
            // 缩进的代码块不能打断段落
            guard state.indent >= Parsing.codeBlockIndent, !state.isBlank, !(state.activeBlockParser.block is Paragraph) else { return nil }
            return BlockStart.of(IndentedCodeBlockParser()).atColumn(state.column + Parsing.codeBlockIndent)
        }
    }
}

final class HtmlBlockParser: BlockParser {
    /// Java 正则里的 \s，只认 ASCII 空白
    private static let space = "[ \\t\\n\\x0B\\f\\r]"
    private static let tagName = "[A-Za-z][A-Za-z0-9-]*"
    private static let attributeName = "[a-zA-Z_:][a-zA-Z0-9:._-]*"
    private static let unquotedValue = "[^\"'=<>`\\x00-\\x20]+"
    private static let singleQuotedValue = "'[^']*'"
    private static let doubleQuotedValue = "\"[^\"]*\""
    private static let attributeValue = "(?:" + unquotedValue + "|" + singleQuotedValue + "|" + doubleQuotedValue + ")"
    private static let attributeValueSpec = "(?:" + space + "*=" + space + "*" + attributeValue + ")"
    private static let attribute = "(?:" + space + "+" + attributeName + attributeValueSpec + "?)"
    /// 属性用占有式的量词，读不成标签时不来回重试
    private static let openTag = "<" + tagName + attribute + "*+" + space + "*/?>"
    private static let closeTag = "</" + tagName + space + "*[>]"

    /// 七种网页块各自的开头和结尾，结尾为 nil 的到空行为止
    private static let blockPatterns: [(opener: UTF16Regex, closer: UTF16Regex?)] = [
        (UTF16Regex("^<(?:script|pre|style|textarea)(?:" + space + "|>|$)", caseInsensitive: true),
         UTF16Regex("</(?:script|pre|style|textarea)>", caseInsensitive: true)),
        (UTF16Regex("^<!--"), UTF16Regex("-->")),
        (UTF16Regex("^<[?]"), UTF16Regex("\\?>")),
        (UTF16Regex("^<![A-Za-z]"), UTF16Regex(">")),
        (UTF16Regex("^<!\\[CDATA\\["), UTF16Regex("\\]\\]>")),
        (UTF16Regex("^</?(?:" +
            "address|article|aside|" +
            "base|basefont|blockquote|body|" +
            "caption|center|col|colgroup|" +
            "dd|details|dialog|dir|div|dl|dt|" +
            "fieldset|figcaption|figure|footer|form|frame|frameset|" +
            "h1|h2|h3|h4|h5|h6|head|header|hr|html|" +
            "iframe|" +
            "legend|li|link|" +
            "main|menu|menuitem|" +
            "nav|noframes|" +
            "ol|optgroup|option|" +
            "p|param|" +
            "search|section|summary|" +
            "table|tbody|td|tfoot|th|thead|title|tr|track|" +
            "ul" +
            ")(?:" + space + "|[/]?[>]|$)", caseInsensitive: true), nil),
        (UTF16Regex("^(?:" + openTag + "|" + closeTag + ")" + space + "*$", caseInsensitive: true), nil),
    ]

    private let html = HtmlBlock()
    private let closingPattern: UTF16Regex?
    private var finished = false
    private var lines: [String] = []

    private init(closingPattern: UTF16Regex?) {
        self.closingPattern = closingPattern
    }

    var block: Block { html }

    func tryContinue(_ state: ParserState) -> BlockContinue? {
        if finished { return nil }
        // 第 6、7 种到空行为止
        if state.isBlank && closingPattern == nil { return nil }
        return .atIndex(state.index)
    }

    func addLine(_ line: SourceLine) {
        let content = String(chars: line.content)
        lines.append(content)
        if let closingPattern, closingPattern.find(in: content) {
            finished = true
        }
    }

    func closeBlock() {
        html.literal = lines.joined(separator: "\n")
    }

    struct Factory: BlockParserFactory {
        func tryStart(_ state: ParserState, _ matched: MatchedBlockParser) -> BlockStart? {
            let nextNonSpace = state.nextNonSpaceIndex
            let line = state.line.content
            guard state.indent < 4 && line[nextNonSpace] == .ascii("<") else { return nil }
            let rest = String(chars: line[nextNonSpace...])
            for (i, patterns) in HtmlBlockParser.blockPatterns.enumerated() {
                // 第 7 种不能打断段落
                if i == 6 && (matched.matchedBlockParser.block is Paragraph || state.activeBlockParser.canHaveLazyContinuationLines) {
                    continue
                }
                if patterns.opener.find(in: rest) {
                    return BlockStart.of(HtmlBlockParser(closingPattern: patterns.closer)).atIndex(state.index)
                }
            }
            return nil
        }
    }
}

final class ListBlockParser: BlockParser {
    private let list: ListBlock
    private var hadBlankLine = false
    private var linesAfterBlank = 0

    init(_ list: ListBlock) {
        self.list = list
    }

    var block: Block { list }
    var isContainer: Bool { true }

    func canContain(_ childBlock: Block) -> Bool {
        guard childBlock is ListItem else { return false }
        // 两项之间隔着空行时列表不紧凑
        if hadBlankLine && linesAfterBlank == 1 {
            list.isTight = false
            hadBlankLine = false
        }
        return true
    }

    func tryContinue(_ state: ParserState) -> BlockContinue? {
        if state.isBlank {
            hadBlankLine = true
            linesAfterBlank = 0
        } else if hadBlankLine {
            linesAfterBlank += 1
        }
        // 列表本身没有前缀，是否结束看里面的项
        return .atIndex(state.index)
    }

    private struct ListData {
        let list: ListBlock
        let contentColumn: Int
    }

    private struct ListMarkerData {
        let list: ListBlock
        let indexAfterMarker: Int
    }

    private static func parseList(_ line: Chars, _ markerIndex: Int, _ markerColumn: Int, inParagraph: Bool) -> ListData? {
        guard let marker = parseListMarker(line, markerIndex) else { return nil }
        let list = marker.list
        let indexAfterMarker = marker.indexAfterMarker
        let markerLength = indexAfterMarker - markerIndex
        // 标记后面的空白按列算，制表符会补到下一个制表位
        let columnAfterMarker = markerColumn + markerLength
        var contentColumn = columnAfterMarker
        var hasContent = false
        for c in line[indexAfterMarker...] {
            if c == .ascii("\t") {
                contentColumn += Parsing.columnsToNextTabStop(contentColumn)
            } else if c == .ascii(" ") {
                contentColumn += 1
            } else {
                hasContent = true
                break
            }
        }

        if inParagraph {
            // 打断段落的有序列表只能从 1 开始，空的列表项不能打断段落
            if let ordered = list as? OrderedList, ordered.markerStartNumber != 1 { return nil }
            if !hasContent { return nil }
        }

        if !hasContent || (contentColumn - columnAfterMarker) > Parsing.codeBlockIndent {
            // 内容在标记后一列开始，多出来的空白算内容的缩进
            contentColumn = columnAfterMarker + 1
        }
        return ListData(list: list, contentColumn: contentColumn)
    }

    private static func parseListMarker(_ line: Chars, _ index: Int) -> ListMarkerData? {
        let c = line[index]
        switch c {
        case .ascii("-"), .ascii("+"), .ascii("*"):
            guard isSpaceTabOrEnd(line, index + 1) else { return nil }
            let list = BulletList()
            list.marker = String(chars: [c])
            return ListMarkerData(list: list, indexAfterMarker: index + 1)
        default:
            return parseOrderedList(line, index)
        }
    }

    private static func parseOrderedList(_ line: Chars, _ index: Int) -> ListMarkerData? {
        var digits = 0
        var i = index
        while i < line.count {
            let c = line[i]
            switch c {
            case .ascii("0")...UInt16.ascii("9"):
                digits += 1
                if digits > 9 { return nil }
            case .ascii("."), .ascii(")"):
                guard digits >= 1 && isSpaceTabOrEnd(line, i + 1) else { return nil }
                let list = OrderedList()
                list.markerStartNumber = Int(String(chars: line[index..<i]))
                list.markerDelimiter = String(chars: [c])
                return ListMarkerData(list: list, indexAfterMarker: i + 1)
            default:
                return nil
            }
            i += 1
        }
        return nil
    }

    private static func isSpaceTabOrEnd(_ line: Chars, _ index: Int) -> Bool {
        guard index < line.count else { return true }
        return line[index] == .ascii(" ") || line[index] == .ascii("\t")
    }

    /// 同一种标记才算同一个列表
    private static func listsMatch(_ a: ListBlock, _ b: ListBlock) -> Bool {
        if let a = a as? BulletList, let b = b as? BulletList {
            return a.marker == b.marker
        }
        if let a = a as? OrderedList, let b = b as? OrderedList {
            return a.markerDelimiter == b.markerDelimiter
        }
        return false
    }

    struct Factory: BlockParserFactory {
        func tryStart(_ state: ParserState, _ matched: MatchedBlockParser) -> BlockStart? {
            let matchedParser = matched.matchedBlockParser
            guard state.indent < Parsing.codeBlockIndent else { return nil }
            let markerIndex = state.nextNonSpaceIndex
            let markerColumn = state.column + state.indent
            // 只写了链接定义的段落也还是开着的段落
            let inParagraph = matchedParser.block is Paragraph
            guard let listData = ListBlockParser.parseList(state.line.content, markerIndex, markerColumn, inParagraph: inParagraph) else {
                return nil
            }
            let newColumn = listData.contentColumn
            let listItemParser = ListItemParser(markerIndent: state.indent, contentIndent: newColumn - state.column)

            // 前面不是同一种列表时开一个新列表，是时只加一项
            if let listParser = matchedParser as? ListBlockParser, ListBlockParser.listsMatch(listParser.list, listData.list) {
                return BlockStart.of(listItemParser).atColumn(newColumn)
            }
            listData.list.isTight = true
            return BlockStart.of(ListBlockParser(listData.list), listItemParser).atColumn(newColumn)
        }
    }
}

final class ListItemParser: BlockParser {
    private let item = ListItem()
    private let contentIndent: Int
    private var lineBlank = false
    private var previousLineBlank = false

    init(markerIndent: Int, contentIndent: Int) {
        self.contentIndent = contentIndent
        item.markerIndent = markerIndent
        item.contentIndent = contentIndent
    }

    var block: Block { item }
    var isContainer: Bool { true }

    func canContain(_ childBlock: Block) -> Bool {
        // 项里的两个块之间隔着空行时列表不紧凑
        if previousLineBlank, let list = item.parent as? ListBlock {
            list.isTight = false
        }
        return true
    }

    func tryContinue(_ state: ParserState) -> BlockContinue? {
        // 只看上一行空不空：代码块这类跨过空行接着写的块，里面的空行不算
        previousLineBlank = lineBlank
        lineBlank = state.isBlank
        if lineBlank {
            // 空的列表项遇到空行就结束
            return item.firstChild == nil ? nil : .atIndex(state.nextNonSpaceIndex)
        }
        if state.indent >= contentIndent {
            return .atColumn(state.column + contentIndent)
        }
        return nil
    }
}

/// 段落开头的链接定义 `[标签]: 地址 "标题"`，可以跨行；剩下的才是段落的内容
final class LinkReferenceDefinitionParser {
    private enum State {
        case startDefinition, label, destination, startTitle, title, paragraph
    }

    private var state = State.startDefinition
    private var lines: [SourceLine] = []
    private var found: [LinkReferenceDefinition] = []
    private var label: String?
    private var destination: String?
    private var titleDelimiter: UInt16 = 0
    private var title: String?
    private var referenceValid = false

    func parse(_ line: SourceLine) {
        lines.append(line)
        if state == .paragraph {
            // 已经是普通段落，后面的行都是内容
            return
        }
        let scanner = Scanner(SourceLines([line]))
        while scanner.hasNext() {
            let success: Bool
            switch state {
            case .startDefinition: success = startDefinition(scanner)
            case .label: success = parseLabel(scanner)
            case .destination: success = parseDestination(scanner)
            case .startTitle: success = startTitle(scanner)
            case .title: success = parseTitle(scanner)
            case .paragraph: preconditionFailure("段落状态不会再解析")
            }
            if !success {
                state = .paragraph
                // 这一行读不成定义，前面读好的定义照样算
                finishReference()
                return
            }
        }
    }

    var paragraphLines: SourceLines { SourceLines(lines) }

    func removeLines(_ count: Int) {
        lines.removeLast(min(count, lines.count))
    }

    func definitions() -> [LinkReferenceDefinition] {
        finishReference()
        return found
    }

    private func startDefinition(_ scanner: Scanner) -> Bool {
        // 前一个定义没有标题时，到这里才算完
        finishReference()
        scanner.whitespace()
        guard scanner.next(.ascii("[")) else { return false }
        state = .label
        label = ""
        if !scanner.hasNext() {
            label! += "\n"
        }
        return true
    }

    private func parseLabel(_ scanner: Scanner) -> Bool {
        let start = scanner.position()
        guard LinkScanner.scanLinkLabelContent(scanner) else { return false }
        label! += scanner.source(start, scanner.position()).content
        if !scanner.hasNext() {
            // 标签跨到下一行
            label! += "\n"
            return true
        }
        guard scanner.next(.ascii("]")), scanner.next(.ascii(":")) else { return false }
        // 标签最多 999 个字符，不能是空的
        guard label!.utf16.count <= 999, !Escaping.normalizeLabelContent(label!).isEmpty else { return false }
        state = .destination
        scanner.whitespace()
        return true
    }

    private func parseDestination(_ scanner: Scanner) -> Bool {
        scanner.whitespace()
        let start = scanner.position()
        guard LinkScanner.scanLinkDestination(scanner) else { return false }
        let raw = scanner.source(start, scanner.position()).chars
        destination = String(chars: raw.first == .ascii("<") ? raw[1..<(raw.count - 1)] : raw[...])

        let whitespace = scanner.whitespace()
        if !scanner.hasNext() {
            // 没有标题的定义到这里就算成了，下一行可能是标题，所以先不结束
            referenceValid = true
            lines.removeAll()
        } else if whitespace == 0 {
            // 地址和标题之间要有空白
            return false
        }
        state = .startTitle
        return true
    }

    private func startTitle(_ scanner: Scanner) -> Bool {
        scanner.whitespace()
        if !scanner.hasNext() {
            state = .startDefinition
            return true
        }
        titleDelimiter = 0
        let c = scanner.peek()
        switch c {
        case .ascii("\""), .ascii("'"): titleDelimiter = c
        case .ascii("("): titleDelimiter = .ascii(")")
        default: break
        }
        if titleDelimiter != 0 {
            state = .title
            title = ""
            scanner.next()
            if !scanner.hasNext() {
                title! += "\n"
            }
        } else {
            // 不是标题，可能是下一个定义
            state = .startDefinition
        }
        return true
    }

    private func parseTitle(_ scanner: Scanner) -> Bool {
        let start = scanner.position()
        guard LinkScanner.scanLinkTitleContent(scanner, endDelimiter: titleDelimiter) else {
            title = nil
            return false
        }
        title! += scanner.source(start, scanner.position()).content
        if !scanner.hasNext() {
            // 标题跨到下一行
            title! += "\n"
            return true
        }
        // 跳过结束的引号，后面只能有空白
        scanner.next()
        scanner.whitespace()
        if scanner.hasNext() {
            title = nil
            return false
        }
        referenceValid = true
        lines.removeAll()
        state = .startDefinition
        return true
    }

    private func finishReference() {
        guard referenceValid, let label, let destination else { return }
        let definition = LinkReferenceDefinition(
            label: label,
            destination: Escaping.unescapeString(destination),
            // 标题还没写完时不算
            title: state == .title ? nil : title.map(Escaping.unescapeString)
        )
        found.append(definition)
        self.label = nil
        referenceValid = false
        self.destination = nil
        title = nil
    }
}
