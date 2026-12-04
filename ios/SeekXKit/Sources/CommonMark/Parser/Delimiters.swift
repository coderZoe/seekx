/// 成对的标记（* _ ~ 这些）的处理：一对开始和结束的标记之间的内容变成什么节点
public protocol DelimiterProcessor: Sendable {
    var openingCharacter: UInt16 { get }
    var closingCharacter: UInt16 { get }
    /// 连着几个才算标记
    var minLength: Int { get }
    /// 用掉开始和结束各几个标记，0 是这一对不算
    func process(_ openingRun: DelimiterRun, _ closingRun: DelimiterRun) -> Int
}

/// 连着的一串同样的标记
public protocol DelimiterRun {
    var canOpen: Bool { get }
    var canClose: Bool { get }
    /// 还剩几个
    var length: Int { get }
    /// 一开始有几个
    var originalLength: Int { get }
    /// 最里面的那个开始标记
    var opener: Text { get }
    /// 最里面的那个结束标记
    var closer: Text { get }
}

/// 解析行内内容时的一串标记，和前后的标记串连成一条链
final class Delimiter: DelimiterRun {
    var characters: [Text]
    let delimiterChar: UInt16
    let originalLength: Int
    let canOpen: Bool
    let canClose: Bool
    var previous: Delimiter?
    weak var next: Delimiter?

    init(characters: [Text], delimiterChar: UInt16, canOpen: Bool, canClose: Bool, previous: Delimiter?) {
        self.characters = characters
        self.delimiterChar = delimiterChar
        self.canOpen = canOpen
        self.canClose = canClose
        self.previous = previous
        originalLength = characters.count
    }

    var length: Int { characters.count }
    var opener: Text { characters[characters.count - 1] }
    var closer: Text { characters[0] }
}

/// * 和 _：一个是斜体，两个是加粗
struct EmphasisDelimiterProcessor: DelimiterProcessor {
    let delimiterChar: UInt16

    var openingCharacter: UInt16 { delimiterChar }
    var closingCharacter: UInt16 { delimiterChar }
    var minLength: Int { 1 }

    func process(_ openingRun: DelimiterRun, _ closingRun: DelimiterRun) -> Int {
        // 规范的"三的倍数"规则
        if (openingRun.canClose || closingRun.canOpen)
            && closingRun.originalLength % 3 != 0
            && (openingRun.originalLength + closingRun.originalLength) % 3 == 0 {
            return 0
        }
        let delimiter = String(chars: [delimiterChar])
        let used: Int
        let emphasis: Node
        if openingRun.length >= 2 && closingRun.length >= 2 {
            used = 2
            emphasis = StrongEmphasis(delimiter: delimiter + delimiter)
        } else {
            used = 1
            emphasis = Emphasis(delimiter: delimiter)
        }
        let opener = openingRun.opener
        for node in Nodes.between(opener, closingRun.closer) {
            emphasis.appendChild(node)
        }
        opener.insertAfter(emphasis)
        return used
    }
}

public enum Nodes {
    /// start 和 end 之间的兄弟节点，不含两头
    public static func between(_ start: Node, _ end: Node) -> [Node] {
        var result: [Node] = []
        var node = start.next
        while let current = node, current !== end {
            result.append(current)
            node = current.next
        }
        return result
    }
}
