/// 照 commonmark-java 的 LinkScanner：读链接的标签、地址和标题
enum LinkScanner {
    /// 读标签里面的字，停在 ] 之前；遇到 [ 时不是标签
    static func scanLinkLabelContent(_ scanner: Scanner) -> Bool {
        while scanner.hasNext() {
            switch scanner.peek() {
            case .ascii("\\"):
                scanner.next()
                if isEscapable(scanner.peek()) { scanner.next() }
            case .ascii("]"):
                return true
            case .ascii("["):
                return false
            default:
                scanner.next()
            }
        }
        return true
    }

    static func scanLinkDestination(_ scanner: Scanner) -> Bool {
        guard scanner.hasNext() else { return false }
        if scanner.next(.ascii("<")) {
            while scanner.hasNext() {
                switch scanner.peek() {
                case .ascii("\\"):
                    scanner.next()
                    if isEscapable(scanner.peek()) { scanner.next() }
                case .ascii("\n"), .ascii("<"):
                    return false
                case .ascii(">"):
                    scanner.next()
                    return true
                default:
                    scanner.next()
                }
            }
            return false
        }
        return scanLinkDestinationWithBalancedParens(scanner)
    }

    static func scanLinkTitle(_ scanner: Scanner) -> Bool {
        guard scanner.hasNext() else { return false }
        let endDelimiter: UInt16
        switch scanner.peek() {
        case .ascii("\""): endDelimiter = .ascii("\"")
        case .ascii("'"): endDelimiter = .ascii("'")
        case .ascii("("): endDelimiter = .ascii(")")
        default: return false
        }
        scanner.next()
        guard scanLinkTitleContent(scanner, endDelimiter: endDelimiter), scanner.hasNext() else { return false }
        scanner.next()
        return true
    }

    /// 读标题里面的字，停在结束的引号或括号之前
    static func scanLinkTitleContent(_ scanner: Scanner, endDelimiter: UInt16) -> Bool {
        while scanner.hasNext() {
            let c = scanner.peek()
            if c == .ascii("\\") {
                scanner.next()
                if isEscapable(scanner.peek()) { scanner.next() }
            } else if c == endDelimiter {
                return true
            } else if endDelimiter == .ascii(")") && c == .ascii("(") {
                return false
            } else {
                scanner.next()
            }
        }
        return true
    }

    private static func scanLinkDestinationWithBalancedParens(_ scanner: Scanner) -> Bool {
        var parens = 0
        var empty = true
        while scanner.hasNext() {
            let c = scanner.peek()
            switch c {
            case .ascii(" "):
                return !empty && parens == 0
            case .ascii("\\"):
                scanner.next()
                if isEscapable(scanner.peek()) { scanner.next() }
            case .ascii("("):
                parens += 1
                if parens > 32 { return false }
                scanner.next()
            case .ascii(")"):
                if parens == 0 { return true }
                parens -= 1
                scanner.next()
            default:
                // Java 的 isISOControl：0 到 0x1F 和 0x7F 到 0x9F
                if c <= 0x1F || (c >= 0x7F && c <= 0x9F) { return !empty && parens == 0 }
                scanner.next()
            }
            empty = false
        }
        return parens == 0
    }

    private static let escapable = AsciiMatcher("!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~")

    private static func isEscapable(_ c: UInt16) -> Bool { escapable.matches(c) }
}
