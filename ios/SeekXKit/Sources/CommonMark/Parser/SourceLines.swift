/// 一行输入，不带行尾的换行
public struct SourceLine {
    public let content: Chars

    public init(_ content: Chars) {
        self.content = content
    }

    public func substring(_ begin: Int, _ end: Int) -> SourceLine {
        SourceLine(Array(content[begin..<end]))
    }
}

/// 几行输入，合起来时行与行之间是换行
public struct SourceLines {
    public private(set) var lines: [SourceLine]

    public init(_ lines: [SourceLine] = []) {
        self.lines = lines
    }

    public mutating func add(_ line: SourceLine) {
        lines.append(line)
    }

    public var isEmpty: Bool { lines.isEmpty }

    /// 合起来的码元
    public var chars: Chars {
        var result: Chars = []
        for (i, line) in lines.enumerated() {
            if i != 0 { result.append(.ascii("\n")) }
            result.append(contentsOf: line.content)
        }
        return result
    }

    /// 合起来的文字
    public var content: String { String(chars: chars) }
}
