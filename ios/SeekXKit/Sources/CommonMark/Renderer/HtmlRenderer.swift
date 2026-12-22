/// 给转网页加上新节点的写法、改标签的属性
public protocol HtmlRendererExtension: Extension {
    func extend(_ builder: HtmlRenderer.Builder)
}

/// 把几种节点写成网页；上下文持有它，所以它对上下文的引用要用 unowned
public protocol NodeRenderer {
    var nodeTypes: [Node.Type] { get }
    func render(_ node: Node)
}

/// 由转网页的上下文建出写某几种节点的 [NodeRenderer]
public typealias HtmlNodeRendererFactory = @Sendable (HtmlNodeRendererContext) -> NodeRenderer

/// 写节点时能用的：输出、设置，以及接着写子节点
public protocol HtmlNodeRendererContext: AnyObject {
    var writer: HtmlWriter { get }
    var softbreak: String { get }
    var shouldEscapeHtml: Bool { get }
    var shouldSanitizeUrls: Bool { get }
    /// 标签的属性，经过扩展加工
    func extendAttributes(_ node: Node, _ tagName: String, _ attributes: Attributes) -> Attributes
    /// 写一个节点，按它的类型交给对应的 [NodeRenderer]
    func render(_ node: Node)
}

/// 改某种节点的标签属性
public protocol AttributeProvider: Sendable {
    func setAttributes(_ node: Node, _ tagName: String, _ attributes: inout Attributes)
}

/// 标签的属性，按加入的先后排
public struct Attributes: Sequence {
    private var entries: [(name: String, value: String)] = []

    public init(_ entries: [(String, String)] = []) {
        for (name, value) in entries {
            self[name] = value
        }
    }

    /// 改已有的属性时位置不变，设成 nil 是去掉
    public subscript(name: String) -> String? {
        get { entries.first { $0.name == name }?.value }
        set {
            if let index = entries.firstIndex(where: { $0.name == name }) {
                if let newValue {
                    entries[index].value = newValue
                } else {
                    entries.remove(at: index)
                }
            } else if let newValue {
                entries.append((name, newValue))
            }
        }
    }

    public var isEmpty: Bool { entries.isEmpty }

    public func makeIterator() -> IndexingIterator<[(name: String, value: String)]> {
        entries.makeIterator()
    }
}

/// 照 commonmark-java 的 HtmlRenderer：把语法树写成网页
public final class HtmlRenderer: Sendable {
    private let softbreak: String
    private let escapeHtml: Bool
    private let sanitizeUrls: Bool
    private let attributeProviders: [AttributeProvider]
    private let nodeRendererFactories: [HtmlNodeRendererFactory]

    /// softbreak 是软换行写成什么；escapeHtml 时原文里的网页标签照文字显示；sanitizeUrls 时只留 http、https、mailto、data 的地址
    public init(softbreak: String = "\n", escapeHtml: Bool = false, sanitizeUrls: Bool = false, extensions: [Extension] = []) {
        let builder = Builder()
        for case let rendererExtension as HtmlRendererExtension in extensions {
            rendererExtension.extend(builder)
        }
        self.softbreak = softbreak
        self.escapeHtml = escapeHtml
        self.sanitizeUrls = sanitizeUrls
        attributeProviders = builder.attributeProviders
        // 扩展的排在内置的前面，同一种节点用先登记的
        nodeRendererFactories = builder.nodeRendererFactories + [{ CoreHtmlNodeRenderer(context: $0) }]
    }

    public func render(_ node: Node) -> String {
        let context = RendererContext(renderer: self)
        context.render(node)
        return context.writer.output
    }

    /// 扩展往这里加自己的部分
    public final class Builder {
        fileprivate var attributeProviders: [AttributeProvider] = []
        fileprivate var nodeRendererFactories: [HtmlNodeRendererFactory] = []

        public func attributeProvider(_ provider: AttributeProvider) {
            attributeProviders.append(provider)
        }

        public func nodeRendererFactory(_ factory: @escaping HtmlNodeRendererFactory) {
            nodeRendererFactories.append(factory)
        }
    }

    private final class RendererContext: HtmlNodeRendererContext {
        let writer = HtmlWriter()
        private let renderer: HtmlRenderer
        private var renderers: [ObjectIdentifier: NodeRenderer] = [:]

        init(renderer: HtmlRenderer) {
            self.renderer = renderer
            for factory in renderer.nodeRendererFactories {
                let nodeRenderer = factory(self)
                for type in nodeRenderer.nodeTypes where renderers[ObjectIdentifier(type)] == nil {
                    renderers[ObjectIdentifier(type)] = nodeRenderer
                }
            }
        }

        var softbreak: String { renderer.softbreak }
        var shouldEscapeHtml: Bool { renderer.escapeHtml }
        var shouldSanitizeUrls: Bool { renderer.sanitizeUrls }

        func extendAttributes(_ node: Node, _ tagName: String, _ attributes: Attributes) -> Attributes {
            var result = attributes
            for provider in renderer.attributeProviders {
                provider.setAttributes(node, tagName, &result)
            }
            return result
        }

        func render(_ node: Node) {
            renderers[ObjectIdentifier(type(of: node))]?.render(node)
        }
    }
}

/// 网页输出：标签、转义过的文字、原样的文字、换行
public final class HtmlWriter {
    public private(set) var output = ""

    public func raw(_ s: String) {
        output += s
    }

    public func text(_ text: String) {
        output += Escaping.escapeHtml(text)
    }

    public func tag(_ name: String, _ attributes: Attributes = Attributes(), voidElement: Bool = false) {
        output += "<"
        output += name
        for (attributeName, value) in attributes {
            output += " "
            output += Escaping.escapeHtml(attributeName)
            output += "=\""
            output += Escaping.escapeHtml(value)
            output += "\""
        }
        if voidElement {
            output += " /"
        }
        output += ">"
    }

    /// 不在行首时换一行
    public func line() {
        if let last = output.utf16.last, last != .ascii("\n") {
            output += "\n"
        }
    }
}

/// 只留这几种协议的地址，其余换成空的
private enum UrlSanitizer {
    private static let protocols: Set<String> = ["http", "https", "mailto", "data"]

    static func sanitize(_ url: String) -> String {
        let stripped = stripHtmlSpaces(url)
        let chars = stripped.chars
        for (i, c) in chars.enumerated() {
            switch c {
            case .ascii("/"), .ascii("#"), .ascii("?"):
                // 没有协议
                return stripped
            case .ascii(":"):
                let scheme = String(chars: chars[0..<i]).lowercased()
                return protocols.contains(scheme) ? stripped : ""
            default:
                continue
            }
        }
        return stripped
    }

    private static func stripHtmlSpaces(_ s: String) -> String {
        let chars = s.chars
        var start = 0
        var end = chars.count
        while end > start && isHtmlSpace(chars[end - 1]) { end -= 1 }
        while start < end && isHtmlSpace(chars[start]) { start += 1 }
        return start == 0 && end == chars.count ? s : String(chars: chars[start..<end])
    }

    private static func isHtmlSpace(_ c: UInt16) -> Bool {
        c == .ascii(" ") || c == .ascii("\t") || c == .ascii("\n") || c == 0x0C || c == .ascii("\r")
    }
}

/// 照 commonmark-java 的 CoreHtmlNodeRenderer：内置节点的网页写法
private final class CoreHtmlNodeRenderer: NodeRenderer {
    private unowned let context: HtmlNodeRendererContext
    private let html: HtmlWriter

    init(context: HtmlNodeRendererContext) {
        self.context = context
        html = context.writer
    }

    let nodeTypes: [Node.Type] = [
        Document.self, Heading.self, Paragraph.self, BlockQuote.self, BulletList.self, FencedCodeBlock.self, HtmlBlock.self,
        ThematicBreak.self, IndentedCodeBlock.self, Link.self, ListItem.self, OrderedList.self, Image.self, Emphasis.self,
        StrongEmphasis.self, Text.self, Code.self, HtmlInline.self, SoftLineBreak.self, HardLineBreak.self,
    ]

    func render(_ node: Node) {
        switch node {
        case is Document:
            renderChildren(node)
        case let heading as Heading:
            let tag = "h\(heading.level)"
            html.line()
            html.tag(tag, attributes(heading, tag))
            renderChildren(heading)
            html.tag("/" + tag)
            html.line()
        case let paragraph as Paragraph:
            let omitP = isInTightList(paragraph)
            if !omitP {
                html.line()
                html.tag("p", attributes(paragraph, "p"))
            }
            renderChildren(paragraph)
            if !omitP {
                html.tag("/p")
                html.line()
            }
        case let quote as BlockQuote:
            html.line()
            html.tag("blockquote", attributes(quote, "blockquote"))
            html.line()
            renderChildren(quote)
            html.line()
            html.tag("/blockquote")
            html.line()
        case let list as BulletList:
            renderList(list, "ul", attributes(list, "ul"))
        case let list as OrderedList:
            let start = list.markerStartNumber ?? 1
            var defaults = Attributes()
            if start != 1 {
                defaults["start"] = String(start)
            }
            renderList(list, "ol", attributes(list, "ol", defaults))
        case let code as FencedCodeBlock:
            var defaults = Attributes()
            if let info = code.info, !info.isEmpty {
                // 说明里第一个空格前面是语言
                let chars = info.chars
                let language = chars.firstIndex(of: .ascii(" ")).map { String(chars: chars[..<$0]) } ?? info
                defaults["class"] = "language-" + language
            }
            renderCodeBlock(code.literal ?? "", code, defaults)
        case let block as HtmlBlock:
            html.line()
            if context.shouldEscapeHtml {
                html.tag("p", attributes(block, "p"))
                html.text(block.literal ?? "")
                html.tag("/p")
            } else {
                html.raw(block.literal ?? "")
            }
            html.line()
        case let thematicBreak as ThematicBreak:
            html.line()
            html.tag("hr", attributes(thematicBreak, "hr"), voidElement: true)
            html.line()
        case let code as IndentedCodeBlock:
            renderCodeBlock(code.literal ?? "", code, Attributes())
        case let link as Link:
            var defaults = Attributes()
            var url = link.destination
            if context.shouldSanitizeUrls {
                url = UrlSanitizer.sanitize(url)
                defaults["rel"] = "nofollow"
            }
            defaults["href"] = url
            if let title = link.title {
                defaults["title"] = title
            }
            html.tag("a", attributes(link, "a", defaults))
            renderChildren(link)
            html.tag("/a")
        case let item as ListItem:
            html.tag("li", attributes(item, "li"))
            renderChildren(item)
            html.tag("/li")
            html.line()
        case let image as Image:
            var url = image.destination
            if context.shouldSanitizeUrls {
                url = UrlSanitizer.sanitize(url)
            }
            var defaults = Attributes()
            defaults["src"] = url
            defaults["alt"] = altText(image)
            if let title = image.title {
                defaults["title"] = title
            }
            html.tag("img", attributes(image, "img", defaults), voidElement: true)
        case let emphasis as Emphasis:
            html.tag("em", attributes(emphasis, "em"))
            renderChildren(emphasis)
            html.tag("/em")
        case let strong as StrongEmphasis:
            html.tag("strong", attributes(strong, "strong"))
            renderChildren(strong)
            html.tag("/strong")
        case let text as Text:
            html.text(text.literal)
        case let code as Code:
            html.tag("code", attributes(code, "code"))
            html.text(code.literal)
            html.tag("/code")
        case let inline as HtmlInline:
            if context.shouldEscapeHtml {
                html.text(inline.literal)
            } else {
                html.raw(inline.literal)
            }
        case is SoftLineBreak:
            html.raw(context.softbreak)
        case let lineBreak as HardLineBreak:
            html.tag("br", attributes(lineBreak, "br"), voidElement: true)
            html.line()
        default:
            break
        }
    }

    private func renderChildren(_ parent: Node) {
        var node = parent.firstChild
        while let current = node {
            let next = current.next
            context.render(current)
            node = next
        }
    }

    private func renderCodeBlock(_ literal: String, _ node: Node, _ codeAttributes: Attributes) {
        html.line()
        html.tag("pre", attributes(node, "pre"))
        html.tag("code", attributes(node, "code", codeAttributes))
        html.text(literal)
        html.tag("/code")
        html.tag("/pre")
        html.line()
    }

    private func renderList(_ list: ListBlock, _ tagName: String, _ listAttributes: Attributes) {
        html.line()
        html.tag(tagName, listAttributes)
        html.line()
        renderChildren(list)
        html.line()
        html.tag("/" + tagName)
        html.line()
    }

    /// 紧凑列表里的段落不写 <p>
    private func isInTightList(_ paragraph: Paragraph) -> Bool {
        (paragraph.parent?.parent as? ListBlock)?.isTight ?? false
    }

    private func attributes(_ node: Node, _ tagName: String, _ defaults: Attributes = Attributes()) -> Attributes {
        context.extendAttributes(node, tagName, defaults)
    }

    /// 图片的替代文字：里面的文字，换行写成换行
    private func altText(_ node: Node) -> String {
        var result = ""
        for child in node.children {
            switch child {
            case let text as Text: result += text.literal
            case let code as Code: result += code.literal
            case is SoftLineBreak, is HardLineBreak: result += "\n"
            default: result += altText(child)
            }
        }
        return result
    }
}
