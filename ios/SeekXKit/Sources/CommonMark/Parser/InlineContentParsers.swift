/// 由某个字符开头的一种行内内容解析出的节点，以及读到了哪里
struct ParsedInline {
    let node: Node
    let position: Position
}

/// 照 commonmark-java 内置的几种行内内容：反斜杠转义、行内代码、实体字符、尖括号链接、网页标签。
/// 每段文字用一个新的，它记着哪些结尾已经找到头也没有，不再从每个开头重新找一遍
final class InlineContentParsers {
    static let triggers: Set<UInt16> = [.ascii("\\"), .ascii("`"), .ascii("&"), .ascii("<")]

    /// 各种长度的反引号串最后一次出现在哪里，找到过头以后才全
    private var backtickPositions: [Int: Position] = [:]
    private var scannedAllBackticks = false
    private var noProcessingInstructionEnd = false
    private var noCommentEnd = false
    private var noCdataEnd = false
    private var noDeclarationEnd = false

    /// 解析 c 开头的内容，都不成时这个字符当普通文字，scanner 停在哪里由调用的地方管
    func parse(_ c: UInt16, _ scanner: Scanner) -> ParsedInline? {
        switch c {
        case .ascii("\\"): return Self.backslash(scanner)
        case .ascii("`"): return backticks(scanner)
        case .ascii("&"): return Self.entity(scanner)
        case .ascii("<"):
            let start = scanner.position()
            if let link = Self.autolink(scanner) { return link }
            scanner.setPosition(start)
            return htmlInline(scanner)
        default: return nil
        }
    }

    // 反斜杠

    private static let escapable = AsciiMatcher("!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~")

    /// 行尾的反斜杠是硬换行，标点前的是转义，其余照原样
    private static func backslash(_ scanner: Scanner) -> ParsedInline? {
        scanner.next()
        let next = scanner.peek()
        if next == .ascii("\n") {
            scanner.next()
            return ParsedInline(node: HardLineBreak(), position: scanner.position())
        }
        if escapable.matches(next) {
            scanner.next()
            return ParsedInline(node: Text(String(chars: [next])), position: scanner.position())
        }
        return ParsedInline(node: Text("\\"), position: scanner.position())
    }

    // 行内代码

    /// 一样多的反引号之间是代码，配不上时这串反引号是普通文字
    private func backticks(_ scanner: Scanner) -> ParsedInline? {
        let start = scanner.position()
        let openingTicks = scanner.matchMultiple(.ascii("`"))
        let afterOpening = scanner.position()
        if scannedAllBackticks, backtickPositions[openingTicks].map({ $0 <= start }) ?? true {
            return ParsedInline(node: Text(scanner.source(start, afterOpening).content), position: afterOpening)
        }

        while scanner.find(.ascii("`")) > 0 {
            let beforeClosing = scanner.position()
            let count = scanner.matchMultiple(.ascii("`"))
            if !scannedAllBackticks { backtickPositions[count] = beforeClosing }
            if count == openingTicks {
                var content = scanner.source(afterOpening, beforeClosing).chars.map { $0 == .ascii("\n") ? .ascii(" ") : $0 }
                // 两头各有一个空格、中间不全是空格时，去掉两头的空格
                if content.count >= 3 && content[0] == .ascii(" ") && content[content.count - 1] == .ascii(" ")
                    && Characters.hasNonSpace(content) {
                    content = Array(content[1..<(content.count - 1)])
                }
                return ParsedInline(node: Code(String(chars: content)), position: scanner.position())
            }
        }

        scannedAllBackticks = true
        return ParsedInline(node: Text(scanner.source(start, afterOpening).content), position: afterOpening)
    }

    // 实体字符

    private static let hex = AsciiMatcher(ranges: ["0"..."9", "A"..."F", "a"..."f"])
    private static let dec = AsciiMatcher(ranges: ["0"..."9"])
    private static let entityStart = AsciiMatcher(ranges: ["A"..."Z", "a"..."z"])
    private static let entityContinue = entityStart.adding(ranges: ["0"..."9"])

    private static func entity(_ scanner: Scanner) -> ParsedInline? {
        let start = scanner.position()
        scanner.next()
        let c = scanner.peek()
        if c == .ascii("#") {
            scanner.next()
            if scanner.next(.ascii("x")) || scanner.next(.ascii("X")) {
                let digits = scanner.match(hex)
                if 1 <= digits && digits <= 6 && scanner.next(.ascii(";")) {
                    return entityNode(scanner, start)
                }
            } else {
                let digits = scanner.match(dec)
                if 1 <= digits && digits <= 7 && scanner.next(.ascii(";")) {
                    return entityNode(scanner, start)
                }
            }
        } else if entityStart.matches(c) {
            scanner.match(entityContinue)
            if scanner.next(.ascii(";")) {
                return entityNode(scanner, start)
            }
        }
        return nil
    }

    private static func entityNode(_ scanner: Scanner, _ start: Position) -> ParsedInline {
        let text = scanner.source(start, scanner.position()).content
        return ParsedInline(node: Text(Html5Entities.entityToString(text)), position: scanner.position())
    }

    // 尖括号里的链接

    private static let uri = UTF16Regex("^[a-zA-Z][a-zA-Z0-9.+-]{1,31}:[^<>\\x00-\\x20]*$")
    private static let email = UTF16Regex(
        "^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*+$"
    )

    private static let angleBrackets = AsciiMatcher("<>")

    /// <网址> 和 <邮箱>
    private static func autolink(_ scanner: Scanner) -> ParsedInline? {
        scanner.next()
        let textStart = scanner.position()
        guard scanner.find(angleBrackets) > 0, scanner.peek() == .ascii(">") else { return nil }
        let content = scanner.source(textStart, scanner.position()).content
        scanner.next()

        let destination: String
        if uri.matches(content) {
            destination = content
        } else if email.matches(content) {
            destination = "mailto:" + content
        } else {
            return nil
        }
        let link = Link(destination: destination, title: nil)
        link.appendChild(Text(content))
        return ParsedInline(node: link, position: scanner.position())
    }

    // 网页标签

    private static let asciiLetter = AsciiMatcher(ranges: ["A"..."Z", "a"..."z"])
    private static let tagNameStart = asciiLetter
    private static let tagNameContinue = tagNameStart.adding("-", ranges: ["0"..."9"])
    private static let attributeStart = asciiLetter.adding("_:")
    private static let attributeContinue = attributeStart.adding(".-", ranges: ["0"..."9"])
    private static let attributeValueEnd = AsciiMatcher(" \t\n\u{0B}\u{0C}\r\"'=<>`")

    private func htmlInline(_ scanner: Scanner) -> ParsedInline? {
        let start = scanner.position()
        scanner.next()
        var c = scanner.peek()
        var matched = false
        if Self.tagNameStart.matches(c) {
            matched = Self.tryOpenTag(scanner)
        } else if c == .ascii("/") {
            matched = Self.tryClosingTag(scanner)
        } else if c == .ascii("?") {
            matched = tryProcessingInstruction(scanner)
        } else if c == .ascii("!") {
            scanner.next()
            c = scanner.peek()
            if c == .ascii("-") {
                matched = tryComment(scanner)
            } else if c == .ascii("[") {
                matched = tryCdata(scanner)
            } else if Self.asciiLetter.matches(c) {
                matched = tryDeclaration(scanner)
            }
        }
        guard matched else { return nil }
        let text = scanner.source(start, scanner.position()).content
        return ParsedInline(node: HtmlInline(text), position: scanner.position())
    }

    private static func tryOpenTag(_ scanner: Scanner) -> Bool {
        // 标签名
        scanner.next()
        scanner.match(tagNameContinue)
        var whitespace = scanner.whitespace() >= 1
        // 属性之前要有空白
        while whitespace && scanner.match(attributeStart) >= 1 {
            scanner.match(attributeContinue)
            whitespace = scanner.whitespace() >= 1
            if scanner.next(.ascii("=")) {
                scanner.whitespace()
                let valueStart = scanner.peek()
                if valueStart == .ascii("'") {
                    scanner.next()
                    if scanner.find(.ascii("'")) < 0 { return false }
                    scanner.next()
                } else if valueStart == .ascii("\"") {
                    scanner.next()
                    if scanner.find(.ascii("\"")) < 0 { return false }
                    scanner.next()
                } else if scanner.find(attributeValueEnd) <= 0 {
                    return false
                }
                // 下一个属性之前也要有空白
                whitespace = scanner.whitespace() >= 1
            }
        }
        scanner.next(.ascii("/"))
        return scanner.next(.ascii(">"))
    }

    private static func tryClosingTag(_ scanner: Scanner) -> Bool {
        scanner.next()
        guard scanner.match(tagNameStart) >= 1 else { return false }
        scanner.match(tagNameContinue)
        scanner.whitespace()
        return scanner.next(.ascii(">"))
    }

    private func tryProcessingInstruction(_ scanner: Scanner) -> Bool {
        if noProcessingInstructionEnd { return false }
        scanner.next()
        while scanner.find(.ascii("?")) >= 0 {
            scanner.next()
            if scanner.next(.ascii(">")) { return true }
        }
        noProcessingInstructionEnd = true
        return false
    }

    private func tryComment(_ scanner: Scanner) -> Bool {
        if noCommentEnd { return false }
        // <!-- 的第二个 -
        scanner.next()
        guard scanner.next(.ascii("-")) else { return false }
        // <!--> 和 <!---> 也算
        if scanner.next(.ascii(">")) || scanner.next("->") { return true }
        while scanner.find(.ascii("-")) >= 0 {
            if scanner.next("-->") { return true }
            scanner.next()
        }
        noCommentEnd = true
        return false
    }

    private func tryCdata(_ scanner: Scanner) -> Bool {
        if noCdataEnd { return false }
        scanner.next()
        guard scanner.next("CDATA[") else { return false }
        while scanner.find(.ascii("]")) >= 0 {
            if scanner.next("]]>") { return true }
            scanner.next()
        }
        noCdataEnd = true
        return false
    }

    private func tryDeclaration(_ scanner: Scanner) -> Bool {
        if noDeclarationEnd { return false }
        scanner.match(Self.asciiLetter)
        guard scanner.find(.ascii(">")) >= 0 else {
            noDeclarationEnd = true
            return false
        }
        scanner.next()
        return true
    }
}
