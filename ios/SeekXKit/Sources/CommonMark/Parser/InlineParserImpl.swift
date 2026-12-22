/// 照 commonmark-java 的 InlineParserImpl：把一个块的文字解析成行内节点（强调、链接、代码、换行这些）
final class InlineParserImpl: InlineParser {
    private let delimiterProcessors: [UInt16: DelimiterProcessor]
    private let definitions: Definitions
    private let specialCharacters: Set<UInt16>

    private var scanner = Scanner([])
    private var contentParsers = InlineContentParsers()
    private var trailingSpaces = 0
    /// 标记串的链，最后一个在这里
    private var lastDelimiter: Delimiter?
    /// 还没配上的 [ 和 ![，最后一个在这里
    private var lastBracket: Bracket?
    /// 已经配出来的强调、链接和图片各套了几层（自己算一层）
    private var nestingDepths: [ObjectIdentifier: Int] = [:]

    init(delimiterProcessors: [DelimiterProcessor], definitions: Definitions) {
        var processors: [UInt16: DelimiterProcessor] = [:]
        let all: [DelimiterProcessor] = [EmphasisDelimiterProcessor(delimiterChar: .ascii("*")), EmphasisDelimiterProcessor(delimiterChar: .ascii("_"))]
            + delimiterProcessors
        for processor in all {
            for c in Set([processor.openingCharacter, processor.closingCharacter]) {
                precondition(processors[c] == nil, "一个字符只能有一种成对标记")
                processors[c] = processor
            }
        }
        self.delimiterProcessors = processors
        self.definitions = definitions
        specialCharacters = Set(processors.keys)
            .union(InlineContentParsers.triggers)
            .union([.ascii("["), .ascii("]"), .ascii("!"), .ascii("\n")])
    }

    func parse(_ lines: SourceLines, into block: Node) {
        scanner = Scanner(lines)
        contentParsers = InlineContentParsers()
        trailingSpaces = 0
        nestingDepths = [:]
        while let nodes = parseInline() {
            for node in nodes {
                block.appendChild(node)
            }
        }
        processDelimiters(nil)
        while lastBracket != nil { removeLastBracket() }
        mergeChildTextNodes(block)
    }

    private func text(_ lines: SourceLines) -> Text {
        Text(lines.content)
    }

    /// 解析下一段，读到头时为 nil
    private func parseInline() -> [Node]? {
        let c = scanner.peek()
        switch c {
        case .ascii("["): return [parseOpenBracket()]
        case .ascii("]"): return [parseCloseBracket()]
        case .ascii("\n"): return [parseLineBreak()]
        case Scanner.end: return nil
        default: break
        }

        // ! 后面跟着 [ 是图片的开头
        if c == .ascii("!") {
            let markerPosition = scanner.position()
            if let nodes = parseLinkMarker() {
                return nodes
            }
            scanner.setPosition(markerPosition)
        }

        if !specialCharacters.contains(c) {
            return [parseText()]
        }

        let position = scanner.position()
        if let parsed = contentParsers.parse(c, scanner) {
            scanner.setPosition(parsed.position)
            return [parsed.node]
        }
        scanner.setPosition(position)

        if let processor = delimiterProcessors[c], let nodes = parseDelimiters(processor, c) {
            return nodes
        }

        // 都不是时当成普通文字
        return [parseText()]
    }

    /// 连着的标记，每个字符一个文字节点，配对时再变成强调这些
    private func parseDelimiters(_ processor: DelimiterProcessor, _ delimiterChar: UInt16) -> [Node]? {
        guard let data = scanDelimiters(processor, delimiterChar) else { return nil }
        let delimiter = Delimiter(characters: data.characters, delimiterChar: delimiterChar,
                                  canOpen: data.canOpen, canClose: data.canClose, previous: lastDelimiter)
        delimiter.previous?.next = delimiter
        lastDelimiter = delimiter
        return data.characters
    }

    private func parseOpenBracket() -> Node {
        let start = scanner.position()
        scanner.next()
        let contentPosition = scanner.position()
        let node = text(scanner.source(start, contentPosition))
        addBracket(Bracket(markerNode: nil, markerPosition: nil, bracketNode: node, bracketPosition: start,
                           contentPosition: contentPosition, previous: lastBracket, previousDelimiter: lastDelimiter))
        return node
    }

    /// ![：图片的开头
    private func parseLinkMarker() -> [Node]? {
        let markerPosition = scanner.position()
        scanner.next()
        let bracketPosition = scanner.position()
        guard scanner.next(.ascii("[")) else { return nil }
        let contentPosition = scanner.position()
        let bangNode = text(scanner.source(markerPosition, bracketPosition))
        let bracketNode = text(scanner.source(bracketPosition, contentPosition))
        addBracket(Bracket(markerNode: bangNode, markerPosition: markerPosition, bracketNode: bracketNode, bracketPosition: bracketPosition,
                           contentPosition: contentPosition, previous: lastBracket, previousDelimiter: lastDelimiter))
        return [bangNode, bracketNode]
    }

    /// ]：和前面的 [ 配成链接或图片，配不上时是普通文字
    private func parseCloseBracket() -> Node {
        let beforeClose = scanner.position()
        scanner.next()
        let afterClose = scanner.position()

        guard let opener = lastBracket else {
            return text(scanner.source(beforeClose, afterClose))
        }
        guard opener.allowed else {
            // 链接里面不能再有链接，这个 [ 作废
            removeLastBracket()
            return text(scanner.source(beforeClose, afterClose))
        }
        if let linkOrImage = parseLinkOrImage(opener, beforeClose) {
            return linkOrImage
        }
        scanner.setPosition(afterClose)
        removeLastBracket()
        return text(scanner.source(beforeClose, afterClose))
    }

    private func parseLinkOrImage(_ opener: Bracket, _ beforeClose: Position) -> Node? {
        // 里面套得太深时方括号当成文字
        guard opener.contentNestingDepth < Parsing.maxInlineNesting, let info = parseLinkInfo(opener, beforeClose) else { return nil }
        let destination: String
        let title: String?
        if let infoDestination = info.destination {
            destination = infoDestination
            title = info.title
        } else {
            // 引用式的链接：用标签找文档里的链接定义，没写标签时用方括号里的字
            let ref = info.label.flatMap { $0.isEmpty ? nil : $0 } ?? scanner.source(opener.contentPosition, beforeClose).content
            guard let definition = definitions.definition(ref) else { return nil }
            destination = definition.destination
            title = definition.title
        }
        if opener.markerNode?.literal == "!" {
            return wrapBracket(opener, Image(destination: destination, title: title), includeMarker: true)
        }
        return wrapBracket(opener, Link(destination: destination, title: title), includeMarker: false)
    }

    private struct LinkInfo {
        let label: String?
        let destination: String?
        let title: String?
    }

    private func parseLinkInfo(_ opener: Bracket, _ beforeClose: Position) -> LinkInfo? {
        let afterClose = scanner.position()

        // 行内的 (地址 "标题")
        if let destinationTitle = Self.parseInlineDestinationTitle(scanner) {
            return LinkInfo(label: nil, destination: destinationTitle.destination, title: destinationTitle.title)
        }
        scanner.setPosition(afterClose)

        // 引用式的 [标签]、[] 或者什么都不跟
        let label = Self.parseLinkLabel(scanner)
        if label == nil {
            scanner.setPosition(afterClose)
        }
        let textIsReference = label?.isEmpty ?? true
        if opener.bracketAfter && textIsReference && opener.markerNode == nil {
            // [foo][bar] 里的 [foo] 不是链接
            return nil
        }
        return LinkInfo(label: label, destination: nil, title: nil)
    }

    /// 把 [ 和 ] 之间的节点放进链接或图片里
    private func wrapBracket(_ opener: Bracket, _ wrapper: Node, includeMarker: Bool) -> Node {
        var node = opener.bracketNode.next
        while let current = node {
            let next = current.next
            wrapper.appendChild(current)
            node = next
        }

        processDelimiters(opener.previousDelimiter)
        mergeChildTextNodes(wrapper)
        if includeMarker {
            opener.markerNode?.unlink()
        }
        opener.bracketNode.unlink()
        removeLastBracket()
        recordNestingDepth(wrapper, opener.contentNestingDepth + 1)

        // 链接里面不能再有链接，前面还没配上的 [ 都作废（图片的不算）
        if opener.markerNode == nil {
            var bracket = lastBracket
            while let current = bracket {
                if current.markerNode == nil {
                    current.allowed = false
                }
                bracket = current.previous
            }
        }
        return wrapper
    }

    private func addBracket(_ bracket: Bracket) {
        lastBracket?.bracketAfter = true
        lastBracket = bracket
    }

    private func removeLastBracket() {
        guard let bracket = lastBracket else { return }
        lastBracket = bracket.previous
        if let outer = lastBracket {
            outer.contentNestingDepth = max(outer.contentNestingDepth, bracket.contentNestingDepth)
        }
    }

    /// 记下刚配出来的 node 套了几层，外面还没配上的方括号里面也就至少这么深
    private func recordNestingDepth(_ node: Node, _ depth: Int) {
        nestingDepths[ObjectIdentifier(node)] = depth
        if let bracket = lastBracket {
            bracket.contentNestingDepth = max(bracket.contentNestingDepth, depth)
        }
    }

    /// 从 first 到 end 之前的兄弟节点里最深的套了几层
    private func nestingDepth(from first: Node?, until end: Node) -> Int {
        var depth = 0
        var node = first
        while let current = node, current !== end {
            depth = max(depth, nestingDepths[ObjectIdentifier(current)] ?? 0)
            node = current.next
        }
        return depth
    }

    private static func parseInlineDestinationTitle(_ scanner: Scanner) -> (destination: String, title: String?)? {
        guard scanner.next(.ascii("(")) else { return nil }
        scanner.whitespace()
        guard let destination = parseLinkDestination(scanner) else { return nil }
        var title: String?
        if scanner.whitespace() >= 1 {
            title = parseLinkTitle(scanner)
            scanner.whitespace()
        }
        guard scanner.next(.ascii(")")) else { return nil }
        return (destination, title)
    }

    private static func parseLinkDestination(_ scanner: Scanner) -> String? {
        let delimiter = scanner.peek()
        let start = scanner.position()
        guard LinkScanner.scanLinkDestination(scanner) else { return nil }
        let raw = scanner.source(start, scanner.position()).chars
        let destination = delimiter == .ascii("<") ? String(chars: raw[1..<(raw.count - 1)]) : String(chars: raw)
        return Escaping.unescapeString(destination)
    }

    private static func parseLinkTitle(_ scanner: Scanner) -> String? {
        let start = scanner.position()
        guard LinkScanner.scanLinkTitle(scanner) else { return nil }
        let raw = scanner.source(start, scanner.position()).chars
        return Escaping.unescapeString(String(chars: raw[1..<(raw.count - 1)]))
    }

    /// [标签]，标签最多 999 个字符
    private static func parseLinkLabel(_ scanner: Scanner) -> String? {
        guard scanner.next(.ascii("[")) else { return nil }
        let start = scanner.position()
        guard LinkScanner.scanLinkLabelContent(scanner) else { return nil }
        let end = scanner.position()
        guard scanner.next(.ascii("]")) else { return nil }
        let content = scanner.source(start, end).chars
        guard content.count <= 999 else { return nil }
        return String(chars: content)
    }

    /// 行尾前面有两个以上空格是硬换行，否则是软换行
    private func parseLineBreak() -> Node {
        scanner.next()
        let hard = trailingSpaces >= 2
        trailingSpaces = 0
        return hard ? HardLineBreak() : SoftLineBreak()
    }

    /// 一直读到下一个特殊字符之前
    private func parseText() -> Node {
        let start = scanner.position()
        scanner.next()
        var c: UInt16
        while true {
            c = scanner.peek()
            if c == Scanner.end || specialCharacters.contains(c) { break }
            scanner.next()
        }
        var content = scanner.source(start, scanner.position()).chars
        if c == .ascii("\n") {
            // 行尾的空格不算内容，个数决定是不是硬换行
            let end = Characters.skipBackwards(.ascii(" "), content, from: content.count - 1, to: 0) + 1
            trailingSpaces = content.count - end
            content = Array(content[0..<end])
        } else if c == Scanner.end {
            // 最后一行末尾的空白不算内容
            let end = Characters.skipSpaceTabBackwards(content, from: content.count - 1, to: 0) + 1
            content = Array(content[0..<end])
        }
        return Text(String(chars: content))
    }

    private struct DelimiterData {
        let characters: [Text]
        let canOpen: Bool
        let canClose: Bool
    }

    /// 读一串标记，看前后的字决定它能不能开始、能不能结束
    private func scanDelimiters(_ processor: DelimiterProcessor, _ delimiterChar: UInt16) -> DelimiterData? {
        let before = scanner.peekPreviousCodePoint()
        let start = scanner.position()

        // 数够了才算
        let count = scanner.matchMultiple(delimiterChar)
        if count < processor.minLength {
            scanner.setPosition(start)
            return nil
        }

        var delimiters: [Text] = []
        scanner.setPosition(start)
        var positionBefore = start
        while scanner.next(delimiterChar) {
            delimiters.append(text(scanner.source(positionBefore, scanner.position())))
            positionBefore = scanner.position()
        }

        let after = scanner.peekCodePoint()
        let end = Int(Scanner.end)
        let beforeIsPunctuation = before == end || Characters.isPunctuation(before)
        let beforeIsWhitespace = before == end || Characters.isWhitespace(before)
        let afterIsPunctuation = after == end || Characters.isPunctuation(after)
        let afterIsWhitespace = after == end || Characters.isWhitespace(after)

        let leftFlanking = !afterIsWhitespace && (!afterIsPunctuation || beforeIsWhitespace || beforeIsPunctuation)
        let rightFlanking = !beforeIsWhitespace && (!beforeIsPunctuation || afterIsWhitespace || afterIsPunctuation)
        let canOpen: Bool
        let canClose: Bool
        if delimiterChar == .ascii("_") {
            canOpen = leftFlanking && (!rightFlanking || beforeIsPunctuation)
            canClose = rightFlanking && (!leftFlanking || afterIsPunctuation)
        } else {
            canOpen = leftFlanking && delimiterChar == processor.openingCharacter
            canClose = rightFlanking && delimiterChar == processor.closingCharacter
        }
        return DelimiterData(characters: delimiters, canOpen: canOpen, canClose: canClose)
    }

    /// 找过、没有开始标记的那一段，按结束标记的字符、长度除以 3 的余数和它能不能开始分开记（规范的"三的倍数"规则看这三样）
    private struct DelimiterSearch: Hashable {
        let delimiterChar: UInt16
        let remainder: Int
        let canOpen: Bool
    }

    /// 从 stackBottom 后面开始，把能配对的标记配成强调这些；配出来会套得太深的不配，标记当成文字
    private func processDelimiters(_ stackBottom: Delimiter?) {
        var openersBottom: [DelimiterSearch: Delimiter] = [:]

        // 找到 stackBottom 后面的第一个
        var closer = lastDelimiter
        while let current = closer, current.previous !== stackBottom {
            closer = current.previous
        }

        // 从前往后找能结束的标记
        while let currentCloser = closer {
            let delimiterChar = currentCloser.delimiterChar
            guard currentCloser.canClose, let processor = delimiterProcessors[delimiterChar] else {
                closer = currentCloser.next
                continue
            }
            let search = DelimiterSearch(delimiterChar: delimiterChar, remainder: currentCloser.originalLength % 3, canOpen: currentCloser.canOpen)
            let openingDelimiterChar = processor.openingCharacter

            // 往前找能配上的开始标记
            var usedDelims = 0
            var openerFound = false
            var created: Node?
            var opener = currentCloser.previous
            // 越往前找包住的内容越多，只看新包进来的那一段有多深
            var contentDepth = 0
            var scanned: Node = currentCloser.closer
            while let currentOpener = opener, currentOpener !== stackBottom, currentOpener !== openersBottom[search] {
                contentDepth = max(contentDepth, nestingDepth(from: currentOpener.opener.next, until: scanned))
                scanned = currentOpener.opener
                if contentDepth >= Parsing.maxInlineNesting { break }
                if currentOpener.canOpen && currentOpener.delimiterChar == openingDelimiterChar {
                    usedDelims = processor.process(currentOpener, currentCloser)
                    if usedDelims > 0 {
                        openerFound = true
                        created = currentOpener.opener.next
                        break
                    }
                }
                opener = currentOpener.previous
            }

            guard openerFound, let foundOpener = opener else {
                // 以后再找这种标记的开始，不用越过这里
                openersBottom[search] = currentCloser.previous
                let next = currentCloser.next
                if !currentCloser.canOpen {
                    // 它不能开始，以后也用不上
                    removeDelimiter(currentCloser)
                }
                closer = next
                continue
            }

            // 去掉用掉的标记
            for _ in 0..<usedDelims {
                foundOpener.characters.removeLast().unlink()
            }
            for _ in 0..<usedDelims {
                currentCloser.characters.removeFirst().unlink()
            }
            removeDelimitersBetween(foundOpener, currentCloser)
            if let created { recordNestingDepth(created, contentDepth + 1) }
            if foundOpener.length == 0 {
                removeDelimiter(foundOpener)
            }
            if currentCloser.length == 0 {
                let next = currentCloser.next
                removeDelimiter(currentCloser)
                closer = next
            }
        }

        // 剩下的都配不上了
        while let last = lastDelimiter, last !== stackBottom {
            removeDelimiter(last)
        }
    }

    private func removeDelimitersBetween(_ opener: Delimiter, _ closer: Delimiter) {
        var delimiter = closer.previous
        while let current = delimiter, current !== opener {
            let previous = current.previous
            removeDelimiter(current)
            delimiter = previous
        }
    }

    /// 从链上摘下，它的文字节点留着
    private func removeDelimiter(_ delimiter: Delimiter) {
        delimiter.previous?.next = delimiter.next
        if let next = delimiter.next {
            next.previous = delimiter.previous
        } else {
            lastDelimiter = delimiter.previous
        }
        delimiter.previous = nil
    }

    private func mergeChildTextNodes(_ node: Node) {
        guard let first = node.firstChild, let last = node.lastChild else { return }
        mergeTextNodesInclusive(first, last)
    }

    /// 连着的文字节点合成一个
    private func mergeTextNodesInclusive(_ fromNode: Node, _ toNode: Node) {
        var first: Text?
        var last: Text?
        var node: Node? = fromNode
        while let current = node {
            if let text = current as? Text {
                if first == nil { first = text }
                last = text
            } else {
                mergeIfNeeded(first, last)
                first = nil
                last = nil
                mergeChildTextNodes(current)
            }
            if current === toNode { break }
            node = current.next
        }
        mergeIfNeeded(first, last)
    }

    private func mergeIfNeeded(_ first: Text?, _ last: Text?) {
        guard let first, let last, first !== last else { return }
        var literal = first.literal
        var node = first.next
        let stop = last.next
        while let current = node, current !== stop {
            literal += (current as! Text).literal
            node = current.next
            current.unlink()
        }
        first.literal = literal
    }
}

/// 还没配上的 [ 或 ![
final class Bracket {
    /// 图片的 !，链接时为 nil
    let markerNode: Text?
    let markerPosition: Position?
    let bracketNode: Text
    let bracketPosition: Position
    /// [ 后面内容开始的位置
    let contentPosition: Position
    let previous: Bracket?
    let previousDelimiter: Delimiter?
    /// 还能不能配成链接
    var allowed = true
    /// 后面还有没有别的 [
    var bracketAfter = false
    /// 里面的强调、链接和图片最多套了几层
    var contentNestingDepth = 0

    init(markerNode: Text?, markerPosition: Position?, bracketNode: Text, bracketPosition: Position,
         contentPosition: Position, previous: Bracket?, previousDelimiter: Delimiter?) {
        self.markerNode = markerNode
        self.markerPosition = markerPosition
        self.bracketNode = bracketNode
        self.bracketPosition = bracketPosition
        self.contentPosition = contentPosition
        self.previous = previous
        self.previousDelimiter = previousDelimiter
    }
}
