/// Markdown 语法树的节点：父节点、第一个和最后一个子节点、前后的兄弟节点
open class Node {
    public private(set) weak var parent: Node?
    public private(set) var firstChild: Node?
    public private(set) weak var lastChild: Node?
    public private(set) weak var previous: Node?
    public private(set) var next: Node?

    public init() {}

    /// 不再用的一棵树一个个节点拆开放掉：靠引用自己放时，一个节点带出下一个，节点多了栈放不下
    deinit {
        var pending = [firstChild, next].compactMap { $0 }
        firstChild = nil
        next = nil
        while var node = pending.popLast() {
            guard isKnownUniquelyReferenced(&node) else { continue }
            if let child = node.firstChild { pending.append(child) }
            if let sibling = node.next { pending.append(sibling) }
            node.firstChild = nil
            node.next = nil
        }
    }

    public func appendChild(_ child: Node) {
        child.unlink()
        child.parent = self
        if let last = lastChild {
            last.next = child
            child.previous = last
            lastChild = child
        } else {
            firstChild = child
            lastChild = child
        }
    }

    public func prependChild(_ child: Node) {
        child.unlink()
        child.parent = self
        if let first = firstChild {
            first.previous = child
            child.next = first
            firstChild = child
        } else {
            firstChild = child
            lastChild = child
        }
    }

    /// 从树上摘下来，子节点跟着走
    public func unlink() {
        let previous = self.previous
        let next = self.next
        if let previous {
            previous.next = next
        } else if let parent {
            parent.firstChild = next
        }
        if let next {
            next.previous = previous
        } else if let parent {
            parent.lastChild = previous
        }
        self.parent = nil
        self.next = nil
        self.previous = nil
    }

    /// 把 sibling 放到自己后面
    public func insertAfter(_ sibling: Node) {
        sibling.unlink()
        sibling.next = next
        sibling.next?.previous = sibling
        sibling.previous = self
        next = sibling
        sibling.parent = parent
        if sibling.next == nil {
            sibling.parent?.lastChild = sibling
        }
    }

    /// 把 sibling 放到自己前面
    public func insertBefore(_ sibling: Node) {
        sibling.unlink()
        sibling.previous = previous
        sibling.previous?.next = sibling
        sibling.next = self
        previous = sibling
        sibling.parent = parent
        if sibling.previous == nil {
            sibling.parent?.firstChild = sibling
        }
    }

    /// 子节点，从前往后；遍历时可以摘下或移动当前这个
    public var children: [Node] {
        var result: [Node] = []
        var node = firstChild
        while let current = node {
            result.append(current)
            node = current.next
        }
        return result
    }
}

/// 块级节点：段落、标题、列表这些
open class Block: Node {}

/// 扩展加的块级节点
open class CustomBlock: Block {}

/// 扩展加的行内节点
open class CustomNode: Node {}

public final class Document: Block {}

public final class Paragraph: Block {}

public final class BlockQuote: Block {}

public final class Heading: Block {
    public var level: Int

    public init(level: Int) {
        self.level = level
    }
}

public final class ThematicBreak: Block {
    public var literal: String?
}

public class ListBlock: Block {
    public var isTight = false
}

public final class BulletList: ListBlock {
    public var marker: String?
}

public final class OrderedList: ListBlock {
    public var markerStartNumber: Int?
    public var markerDelimiter: String?
}

public final class ListItem: Block {
    public var markerIndent: Int?
    public var contentIndent: Int?
}

public final class FencedCodeBlock: Block {
    public var fenceCharacter: String?
    public var openingFenceLength: Int?
    public var closingFenceLength: Int?
    public var fenceIndent = 0
    public var info: String?
    public var literal: String?
}

public final class IndentedCodeBlock: Block {
    public var literal: String?
}

public final class HtmlBlock: Block {
    public var literal: String?
}

public final class LinkReferenceDefinition: Block {
    public let label: String
    public let destination: String
    public let title: String?

    public init(label: String, destination: String, title: String?) {
        self.label = label
        self.destination = destination
        self.title = title
    }
}

public final class Text: Node {
    public var literal: String

    public init(_ literal: String) {
        self.literal = literal
    }
}

public final class Code: Node {
    public var literal: String

    public init(_ literal: String) {
        self.literal = literal
    }
}

public final class Emphasis: Node {
    public let delimiter: String

    public init(delimiter: String) {
        self.delimiter = delimiter
    }
}

public final class StrongEmphasis: Node {
    public let delimiter: String

    public init(delimiter: String) {
        self.delimiter = delimiter
    }
}

public final class Link: Node {
    public var destination: String
    public var title: String?

    public init(destination: String, title: String?) {
        self.destination = destination
        self.title = title
    }
}

public final class Image: Node {
    public var destination: String
    public var title: String?

    public init(destination: String, title: String?) {
        self.destination = destination
        self.title = title
    }
}

public final class HtmlInline: Node {
    public var literal: String

    public init(_ literal: String) {
        self.literal = literal
    }
}

public final class SoftLineBreak: Node {}

public final class HardLineBreak: Node {}
