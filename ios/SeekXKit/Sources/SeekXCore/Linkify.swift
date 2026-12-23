internal import CommonMark
import Foundation

/// 网页发帖编辑器的 markdown-it 开着 linkify：照它把正文字里的网址、@名字换成链接（`LinkifyRules`），
/// 链接的地址和显示的字照 markdown-it 的 normalizeLink、normalizeLinkText
struct Linkify: ParserExtension, PostProcessor {
    private static let http = "http://"

    func extend(_ builder: CommonMark.Parser.Builder) {
        builder.postProcessor(self)
    }

    func process(_ document: Node) -> Node {
        visit(document)
        return document
    }

    /// 链接和图片里面的字不再认
    private func visit(_ node: Node) {
        if node is Link || node is Image { return }
        if let text = node as? Text {
            linkify(text)
            return
        }
        for child in node.children {
            visit(child)
        }
    }

    /// 把一段字里认出的链接换成链接节点，前后的字留成原样
    private func linkify(_ node: Text) {
        let text = node.literal as NSString
        let found = LinkifyRules.match(node.literal)
        guard !found.isEmpty else { return }
        var done = 0
        for link in found {
            if link.start > done {
                node.insertBefore(Text(text.substring(with: NSRange(location: done, length: link.start - done))))
            }
            let element = Link(destination: MarkdownUrl.href(link.url), title: nil)
            element.appendChild(Text(shownText(link)))
            node.insertBefore(element)
            done = link.end
        }
        if done < text.length {
            node.insertBefore(Text(text.substring(from: done)))
        }
        node.unlink()
    }

    /// 不带协议的网址照网页先补上 http:// 再去掉
    private func shownText(_ link: LinkifyRules.Found) -> String {
        guard link.schema.isEmpty else { return MarkdownUrl.text(link.text) }
        return String(MarkdownUrl.text(Self.http + link.text).trimmingPrefix(Self.http))
    }
}

/// 网页渲染链接时把 nsapp: 链接的地址挪进 data-href、href 换成空的脚本地址，正文解析靠 data-href 认出投票和收款码
struct NsappLinks: HtmlRendererExtension, AttributeProvider {
    private static let scheme = "nsapp:"
    private static let deadHref = "javascript://void(0)"

    func extend(_ builder: HtmlRenderer.Builder) {
        builder.attributeProvider(self)
    }

    func setAttributes(_ node: Node, _ tagName: String, _ attributes: inout Attributes) {
        guard let link = node as? Link, link.destination.lowercased().hasPrefix(Self.scheme) else { return }
        attributes["href"] = Self.deadHref
        attributes["data-href"] = link.destination
    }
}
