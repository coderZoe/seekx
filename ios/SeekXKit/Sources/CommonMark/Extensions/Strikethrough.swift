/// GitHub 式的删除线：一个或两个 ~ 包起来，照 commonmark-java 的 commonmark-ext-gfm-strikethrough
public struct StrikethroughExtension: ParserExtension, HtmlRendererExtension {
    public init() {}

    public func extend(_ builder: Parser.Builder) {
        builder.customDelimiterProcessor(StrikethroughDelimiterProcessor())
    }

    public func extend(_ builder: HtmlRenderer.Builder) {
        builder.nodeRendererFactory { StrikethroughHtmlNodeRenderer(context: $0) }
    }
}

public final class Strikethrough: CustomNode {
    public let delimiter: String

    public init(delimiter: String) {
        self.delimiter = delimiter
    }
}

private struct StrikethroughDelimiterProcessor: DelimiterProcessor {
    var openingCharacter: UInt16 { .ascii("~") }
    var closingCharacter: UInt16 { .ascii("~") }
    var minLength: Int { 1 }

    /// 两头的 ~ 一样多、不超过两个才算
    func process(_ openingRun: DelimiterRun, _ closingRun: DelimiterRun) -> Int {
        guard openingRun.length == closingRun.length && openingRun.length <= 2 else { return 0 }
        let opener = openingRun.opener
        let delimiter = openingRun.length == 1 ? opener.literal : opener.literal + opener.literal
        let strikethrough = Strikethrough(delimiter: delimiter)
        for node in Nodes.between(opener, closingRun.closer) {
            strikethrough.appendChild(node)
        }
        opener.insertAfter(strikethrough)
        return openingRun.length
    }
}

private final class StrikethroughHtmlNodeRenderer: NodeRenderer {
    private unowned let context: HtmlNodeRendererContext
    private let html: HtmlWriter

    init(context: HtmlNodeRendererContext) {
        self.context = context
        html = context.writer
    }

    let nodeTypes: [Node.Type] = [Strikethrough.self]

    func render(_ node: Node) {
        html.tag("del", context.extendAttributes(node, "del", Attributes()))
        var child = node.firstChild
        while let current = child {
            let next = current.next
            context.render(current)
            child = next
        }
        html.tag("/del")
    }
}
