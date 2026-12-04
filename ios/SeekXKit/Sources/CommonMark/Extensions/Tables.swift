/// GitHub 式的表格，照 commonmark-java 的 commonmark-ext-gfm-tables
public struct TablesExtension: ParserExtension, HtmlRendererExtension {
    public init() {}

    public func extend(_ builder: Parser.Builder) {
        builder.customBlockParserFactory(TableBlockParser.Factory())
    }

    public func extend(_ builder: HtmlRenderer.Builder) {
        builder.nodeRendererFactory { TableHtmlNodeRenderer(context: $0) }
    }
}

public final class TableBlock: CustomBlock {}

public final class TableHead: CustomNode {}

public final class TableBody: CustomNode {}

public final class TableRow: CustomNode {}

public final class TableCell: CustomNode {
    public enum Alignment {
        case left, center, right
    }

    public var isHeader = false
    public var alignment: Alignment?
    /// 分隔行里这一列有几个 - 和 :
    public var width = 0
}

private final class TableBlockParser: BlockParser {
    private let table = TableBlock()
    private var rowLines: [SourceLine]
    private let columns: [CellInfo]
    private var lazyContinuation = true

    private struct CellInfo {
        let alignment: TableCell.Alignment?
        let width: Int
    }

    private init(columns: [CellInfo], headerLine: SourceLine) {
        self.columns = columns
        rowLines = [headerLine]
    }

    var block: Block { table }
    var canHaveLazyContinuationLines: Bool { lazyContinuation }

    func tryContinue(_ state: ParserState) -> BlockContinue? {
        let content = state.line.content
        guard let pipe = Characters.find(.ascii("|"), in: content, from: state.nextNonSpaceIndex) else { return nil }
        if pipe == state.nextNonSpaceIndex && Characters.skipSpaceTab(content, from: pipe + 1, to: content.count) == content.count {
            // 只有一个 | 的行不是表格的一行，表格到此为止，这一行也不能接进来
            lazyContinuation = false
            return nil
        }
        return .atIndex(state.index)
    }

    func addLine(_ line: SourceLine) {
        rowLines.append(line)
    }

    func parseInlines(_ inlineParser: InlineParser) {
        let head = TableHead()
        table.appendChild(head)
        let headerRow = TableRow()
        head.appendChild(headerRow)

        let headerCells = Self.split(rowLines[0])
        let headerColumns = headerCells.count
        for (i, cell) in headerCells.enumerated() {
            let tableCell = parseCell(cell, i, inlineParser)
            tableCell.isHeader = true
            headerRow.appendChild(tableCell)
        }

        // 第二行是分隔行，从第三行起是表格内容
        var body: TableBody?
        for rowLine in rowLines.dropFirst(2) {
            let cells = Self.split(rowLine)
            let row = TableRow()
            // 列数照表头，多的不要，少的补空格子
            for i in 0..<headerColumns {
                let cell = i < cells.count ? cells[i] : SourceLine([])
                row.appendChild(parseCell(cell, i, inlineParser))
            }
            if body == nil {
                let newBody = TableBody()
                table.appendChild(newBody)
                body = newBody
            }
            body?.appendChild(row)
        }
    }

    private func parseCell(_ cell: SourceLine, _ column: Int, _ inlineParser: InlineParser) -> TableCell {
        let tableCell = TableCell()
        if column < columns.count {
            tableCell.alignment = columns[column].alignment
            tableCell.width = columns[column].width
        }
        let content = cell.content
        let start = Characters.skipSpaceTab(content, from: 0, to: content.count)
        let end = Characters.skipSpaceTabBackwards(content, from: content.count - 1, to: start)
        inlineParser.parse(SourceLines([cell.substring(start, end + 1)]), into: tableCell)
        return tableCell
    }

    /// 按 | 分成格子，两头的 | 可以省，\| 是格子里的 |
    private static func split(_ line: SourceLine) -> [SourceLine] {
        let row = line.content
        let nonSpace = Characters.skipSpaceTab(row, from: 0, to: row.count)
        var cellStart = nonSpace
        var cellEnd = row.count
        if row[nonSpace] == .ascii("|") {
            // 开头有 |，末尾的 | 也去掉
            cellStart = nonSpace + 1
            let nonSpaceEnd = Characters.skipSpaceTabBackwards(row, from: row.count - 1, to: cellStart)
            cellEnd = nonSpaceEnd + 1
        }
        var cells: [SourceLine] = []
        var current: Chars = []
        var i = cellStart
        while i < cellEnd {
            let c = row[i]
            switch c {
            case .ascii("\\"):
                if i + 1 < cellEnd && row[i + 1] == .ascii("|") {
                    current.append(.ascii("|"))
                    i += 1
                } else {
                    current.append(.ascii("\\"))
                }
            case .ascii("|"):
                cells.append(SourceLine(current))
                current = []
            default:
                current.append(c)
            }
            i += 1
        }
        if !current.isEmpty {
            cells.append(SourceLine(current))
        }
        return cells
    }

    /// 分隔行：每列是 - 组成的，两头可以有 : 表示对齐，列之间是 |
    private static func parseSeparator(_ s: Chars) -> [CellInfo]? {
        var columns: [CellInfo] = []
        var pipes = 0
        var valid = false
        var i = 0
        var width = 0
        while i < s.count {
            let c = s[i]
            switch c {
            case .ascii("|"):
                i += 1
                pipes += 1
                // 两列之间只能有一个 |
                if pipes > 1 { return nil }
                // 有 | 才算分隔行，不然可能是标题的 ---
                valid = true
            case .ascii("-"), .ascii(":"):
                // 第一列以后，列之间要有 |
                if pipes == 0 && !columns.isEmpty { return nil }
                var left = false
                var right = false
                if c == .ascii(":") {
                    left = true
                    i += 1
                    width += 1
                }
                var haveDash = false
                while i < s.count && s[i] == .ascii("-") {
                    i += 1
                    width += 1
                    haveDash = true
                }
                if !haveDash { return nil }
                if i < s.count && s[i] == .ascii(":") {
                    right = true
                    i += 1
                    width += 1
                }
                columns.append(CellInfo(alignment: alignment(left: left, right: right), width: width))
                width = 0
                pipes = 0
            case .ascii(" "), .ascii("\t"):
                i += 1
            default:
                return nil
            }
        }
        return valid ? columns : nil
    }

    private static func alignment(left: Bool, right: Bool) -> TableCell.Alignment? {
        switch (left, right) {
        case (true, true): return .center
        case (true, false): return .left
        case (false, true): return .right
        case (false, false): return nil
        }
    }

    struct Factory: BlockParserFactory {
        func tryStart(_ state: ParserState, _ matched: MatchedBlockParser) -> BlockStart? {
            // 段落只有一行、里面有 |，这一行是分隔行时，两行合成表格
            let paragraphLines = matched.paragraphLines.lines
            guard paragraphLines.count == 1, Characters.find(.ascii("|"), in: paragraphLines[0].content, from: 0) != nil else { return nil }
            let line = state.line
            let separatorLine = line.substring(state.index, line.content.count)
            guard let columns = TableBlockParser.parseSeparator(separatorLine.content), !columns.isEmpty else { return nil }
            let paragraph = paragraphLines[0]
            let headerCells = TableBlockParser.split(paragraph)
            // 分隔行的列不能比表头少
            guard columns.count >= headerCells.count else { return nil }
            return BlockStart.of(TableBlockParser(columns: columns, headerLine: paragraph))
                .atIndex(state.index)
                .replaceActiveBlockParser()
        }
    }
}

private final class TableHtmlNodeRenderer: NodeRenderer {
    private unowned let context: HtmlNodeRendererContext
    private let html: HtmlWriter

    init(context: HtmlNodeRendererContext) {
        self.context = context
        html = context.writer
    }

    let nodeTypes: [Node.Type] = [TableBlock.self, TableHead.self, TableBody.self, TableRow.self, TableCell.self]

    func render(_ node: Node) {
        switch node {
        case is TableBlock: wrap(node, "table")
        case is TableHead: wrap(node, "thead")
        case is TableBody: wrap(node, "tbody")
        case is TableRow: wrap(node, "tr")
        case let cell as TableCell:
            let tag = cell.isHeader ? "th" : "td"
            var defaults = Attributes()
            if let alignment = cell.alignment {
                defaults["align"] = switch alignment {
                case .left: "left"
                case .center: "center"
                case .right: "right"
                }
            }
            html.line()
            html.tag(tag, context.extendAttributes(cell, tag, defaults))
            renderChildren(cell)
            html.tag("/" + tag)
            html.line()
        default:
            break
        }
    }

    private func wrap(_ node: Node, _ tag: String) {
        html.line()
        html.tag(tag, context.extendAttributes(node, tag, Attributes()))
        renderChildren(node)
        html.tag("/" + tag)
        html.line()
    }

    private func renderChildren(_ parent: Node) {
        var node = parent.firstChild
        while let current = node {
            let next = current.next
            context.render(current)
            node = next
        }
    }
}
