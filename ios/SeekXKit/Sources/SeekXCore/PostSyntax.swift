internal import CommonMark

/// 站点帖子和回复的 Markdown 比私信多的三种写法：提示块（引用的第一行是 `[!类型]`）、折叠块（`::: details 标题`）、标签页（`:::: tabs` 里一个个 `::: tab-item 标签名`），
/// 转成和站点一样的 HTML 再交给 [ContentParser]；放在列表、引用里，或者互相套着，都和网页一样认
struct PostSyntax: ParserExtension, HtmlRendererExtension {
    func extend(_ builder: CommonMark.Parser.Builder) {
        builder.customBlockParserFactory(ContainerStart())
        builder.postProcessor(AlertQuotes())
    }

    func extend(_ builder: HtmlRenderer.Builder) {
        builder.nodeRendererFactory { PostNodeRenderer(context: $0) }
    }
}

/// 缩进这么多列以上算代码块，不认容器的开头和收尾
private let codeIndent = 4

private final class FoldNode: CustomBlock {
    let title: String
    init(title: String) { self.title = title }
}

private final class TabsNode: CustomBlock {}

private final class TabNode: CustomBlock {
    let title: String
    init(title: String) { self.title = title }
}

private final class AlertNode: CustomBlock {
    let kind: AlertKind
    let fold: AlertFold
    let title: String

    init(kind: AlertKind, fold: AlertFold, title: String) {
        self.kind = kind
        self.fold = fold
        self.title = title
    }
}

/// 容器的开头：三个以上冒号，后面是 `details 标题`、`tabs` 或 `tab-item 标签名`，别的不认，照原样当文字
private struct ContainerStart: BlockParserFactory {
    private static let opening = UTF16Regex("^(:{3,})(.*)$")
    private static let details = UTF16Regex("^details[ \\t\\x0B\\f]+(.+)$")
    private static let tab = UTF16Regex("^tab-item[ \\t\\x0B\\f]+(.+)$")

    func tryStart(_ state: ParserState, _ matched: MatchedBlockParser) -> BlockStart? {
        guard state.indent < codeIndent else { return nil }
        let line = state.line.content
        let rest = String(decoding: line[state.nextNonSpaceIndex...], as: UTF16.self)
        guard let match = Self.opening.wholeMatch(in: rest), let fence = match.group(1) else { return nil }
        let info = (match.group(2) ?? "").trimmed
        let node: CustomBlock
        if let title = Self.details.wholeMatch(in: info)?.group(1) {
            node = FoldNode(title: title)
        } else if let title = Self.tab.wholeMatch(in: info)?.group(1) {
            node = TabNode(title: title)
        } else if info == "tabs" {
            node = TabsNode()
        } else {
            return nil
        }
        return BlockStart.of(ContainerParser(node: node, fence: fence.utf16.count)).atIndex(line.count)
    }
}

/// 容器里面是普通的 Markdown，遇到一行冒号不少于开头的收尾就结束
private final class ContainerParser: BlockParser {
    private let node: CustomBlock
    private let fence: Int

    init(node: CustomBlock, fence: Int) {
        self.node = node
        self.fence = fence
    }

    var block: CommonMark.Block { node }
    var isContainer: Bool { true }
    func canContain(_ childBlock: CommonMark.Block) -> Bool { true }

    func tryContinue(_ state: ParserState) -> BlockContinue? {
        let rest = state.line.content[state.nextNonSpaceIndex...]
        let colons = rest.prefix { $0 == UInt16(ascii: ":") }.count
        let after = String(decoding: rest.dropFirst(colons), as: UTF16.self)
        if state.indent < codeIndent && colons >= fence && after.isBlank {
            return .finished
        }
        return .atIndex(state.index)
    }
}

/// 第一行是 `[!类型]`、下面还有内容的引用换成提示块，类型照站点转成小写再认
private struct AlertQuotes: PostProcessor {
    private static let marker = UTF16Regex("^\\[!(note|tip|important|warning|caution)]([+-]?)(?:[ \\t\\n\\x0B\\f\\r]+(.*))?$")

    func process(_ document: Node) -> Node {
        visit(document)
        return document
    }

    /// 里面的先换，再看自己
    private func visit(_ node: Node) {
        for child in node.children {
            visit(child)
        }
        if let quote = node as? BlockQuote {
            toAlert(quote)
        }
    }

    private func toAlert(_ quote: BlockQuote) {
        guard let paragraph = quote.firstChild as? Paragraph,
              let marker = paragraph.firstChild as? Text,
              let lineBreak = marker.next, lineBreak is SoftLineBreak || lineBreak is HardLineBreak,
              let match = Self.marker.wholeMatch(in: marker.literal.trimmed.lowercased()),
              let kind = match.group(1).flatMap(AlertKind.init(rawValue:)) else { return }
        let fold: AlertFold = switch match.group(2) {
        case "+": .open
        case "-": .closed
        default: .fixed
        }
        marker.unlink()
        lineBreak.unlink()
        if paragraph.firstChild == nil {
            paragraph.unlink()
        }
        let alert = AlertNode(kind: kind, fold: fold, title: (match.group(3) ?? "").trimmed.nonEmpty ?? kind.title)
        for child in quote.children {
            alert.appendChild(child)
        }
        quote.insertAfter(alert)
        quote.unlink()
    }
}

/// 三种写法的 HTML 照站点的插件生成，[ContentParser] 认的就是这个样子
private final class PostNodeRenderer: NodeRenderer {
    private unowned let context: HtmlNodeRendererContext
    private let html: HtmlWriter

    init(context: HtmlNodeRendererContext) {
        self.context = context
        html = context.writer
    }

    let nodeTypes: [Node.Type] = [FoldNode.self, TabsNode.self, TabNode.self, AlertNode.self]

    func render(_ node: Node) {
        switch node {
        case let fold as FoldNode:
            wrap(fold, "details") { titled("summary", Attributes(), fold.title) }
        case let tabs as TabsNode:
            wrap(tabs, "div", Attributes([("class", "nsk-magic-tabs")]))
        case let tab as TabNode:
            titled("div", Attributes([("class", "nsk-magic-tab-title")]), tab.title)
            wrap(tab, "div", Attributes([("class", "nsk-magic-tab-body")]))
        case let alert as AlertNode:
            let foldable = alert.fold != .fixed
            var attributes = Attributes([("class", "markdown-alert markdown-alert-\(alert.kind.key)")])
            if alert.fold == .open {
                attributes["open"] = ""
            }
            wrap(alert, foldable ? "details" : "div", attributes) {
                titled(foldable ? "summary" : "span", Attributes([("class", "markdown-alert-title")]), alert.title)
            }
        default:
            break
        }
    }

    private func titled(_ tag: String, _ attributes: Attributes, _ title: String) {
        html.tag(tag, attributes)
        html.text(title)
        html.tag("/" + tag)
    }

    private func wrap(_ node: Node, _ tag: String, _ attributes: Attributes = Attributes(), head: () -> Void = {}) {
        html.line()
        html.tag(tag, attributes)
        head()
        for child in node.children {
            context.render(child)
        }
        html.tag("/" + tag)
        html.line()
    }
}
