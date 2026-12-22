/// 扫描到哪一行的第几个码元
public struct Position: Comparable {
    let lineIndex: Int
    let index: Int

    public static func < (a: Position, b: Position) -> Bool {
        (a.lineIndex, a.index) < (b.lineIndex, b.index)
    }
}

/// 逐个码元读几行输入：行与行之间读出一个换行，最后一行后面没有
public final class Scanner {
    /// 读到头了，或者往前已经没有了
    public static let end: UInt16 = 0

    private let lines: [SourceLine]
    private var lineIndex: Int
    private var index: Int
    private var line: Chars = []

    init(_ lines: [SourceLine], lineIndex: Int = 0, index: Int = 0) {
        self.lines = lines
        self.lineIndex = lineIndex
        self.index = index
        if !lines.isEmpty {
            line = lines[lineIndex].content
        }
    }

    public convenience init(_ lines: SourceLines) {
        self.init(lines.lines)
    }

    public func peek() -> UInt16 {
        if index < line.count { return line[index] }
        return lineIndex < lines.count - 1 ? .ascii("\n") : Scanner.end
    }

    /// 下一个字，代理对合成一个
    public func peekCodePoint() -> Int {
        if index < line.count {
            let c = line[index]
            if UTF16.isLeadSurrogate(c), index + 1 < line.count, UTF16.isTrailSurrogate(line[index + 1]) {
                return Int(UTF16.decode(UTF16.EncodedScalar([c, line[index + 1]])).value)
            }
            return Int(c)
        }
        return lineIndex < lines.count - 1 ? 0x0A : Int(Scanner.end)
    }

    /// 前一个字，代理对合成一个
    public func peekPreviousCodePoint() -> Int {
        if index > 0 {
            let prev = index - 1
            let c = line[prev]
            if UTF16.isTrailSurrogate(c), prev > 0, UTF16.isLeadSurrogate(line[prev - 1]) {
                return Int(UTF16.decode(UTF16.EncodedScalar([line[prev - 1], c])).value)
            }
            return Int(c)
        }
        return lineIndex > 0 ? 0x0A : Int(Scanner.end)
    }

    public func hasNext() -> Bool {
        index < line.count || lineIndex < lines.count - 1
    }

    public func next() {
        index += 1
        if index > line.count {
            lineIndex += 1
            line = lineIndex < lines.count ? lines[lineIndex].content : []
            index = 0
        }
    }

    /// 下一个是 c 时读过去
    @discardableResult
    public func next(_ c: UInt16) -> Bool {
        guard peek() == c else { return false }
        next()
        return true
    }

    /// 这一行接下来是 content 时读过去，content 里不能有换行
    @discardableResult
    public func next(_ content: String) -> Bool {
        let units = content.chars
        guard index < line.count, index + units.count <= line.count else { return false }
        for (i, unit) in units.enumerated() where line[index + i] != unit {
            return false
        }
        index += units.count
        return true
    }

    /// 读过连着的 c，返回读了几个
    @discardableResult
    public func matchMultiple(_ c: UInt16) -> Int {
        var count = 0
        while peek() == c {
            count += 1
            next()
        }
        return count
    }

    @discardableResult
    func match(_ matcher: AsciiMatcher) -> Int {
        var count = 0
        while matcher.matches(peek()) {
            count += 1
            next()
        }
        return count
    }

    /// 读过空白，返回读了几个
    @discardableResult
    public func whitespace() -> Int {
        var count = 0
        while true {
            switch peek() {
            case .ascii(" "), .ascii("\t"), .ascii("\n"), 0x0B, 0x0C, .ascii("\r"):
                count += 1
                next()
            default:
                return count
            }
        }
    }

    /// 一直读到 c 之前，返回读了几个；读到头也没有时为 -1
    @discardableResult
    public func find(_ c: UInt16) -> Int {
        var count = 0
        while true {
            let current = peek()
            if current == Scanner.end { return -1 }
            if current == c { return count }
            count += 1
            next()
        }
    }

    @discardableResult
    func find(_ matcher: AsciiMatcher) -> Int {
        var count = 0
        while true {
            let current = peek()
            if current == Scanner.end { return -1 }
            if matcher.matches(current) { return count }
            count += 1
            next()
        }
    }

    public func position() -> Position {
        Position(lineIndex: lineIndex, index: index)
    }

    public func setPosition(_ position: Position) {
        lineIndex = position.lineIndex
        index = position.index
        line = lines[lineIndex].content
    }

    /// 两个位置之间的输入
    public func source(_ begin: Position, _ end: Position) -> SourceLines {
        if begin.lineIndex == end.lineIndex {
            return SourceLines([lines[begin.lineIndex].substring(begin.index, end.index)])
        }
        var result = SourceLines()
        let first = lines[begin.lineIndex]
        result.add(first.substring(begin.index, first.content.count))
        for i in (begin.lineIndex + 1)..<end.lineIndex {
            result.add(lines[i])
        }
        result.add(lines[end.lineIndex].substring(0, end.index))
        return result
    }
}
