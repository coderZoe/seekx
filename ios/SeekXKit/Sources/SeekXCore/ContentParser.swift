internal import SwiftSoup

/// 正文里的元素最多套几层（引用套引用、列表套列表这些），再往里只留文字。列表每层是两个元素、缩进 35，套到 10 层手机上已经没有地方显示字；
/// 解析和显示都是一层层往里走，不设上限时别人发一段套几千层的内容就能让栈放不下
private let maxNesting = 20

/// 把站点渲染好的正文 HTML 解析成内容块；postId 是正文所在的帖子，指向这个帖子某一层的链接变成楼层引用，不在帖子里的内容为 nil
struct ContentParser {
    let postId: Int?

    private static let headings: Set<String> = ["h1", "h2", "h3", "h4", "h5", "h6"]
    private static let containers: Set<String> = ["div", "section", "article", "center", "figure"]
    private static let jumpPath = "/jump?to="

    func parse(_ article: HtmlElement) -> CommentBody { CommentBody(sections: toSections(parseBlocks(article))) }

    /// parent 里的内容；里面套得太深的地方先换成文字（会改 parent）
    func parseBlocks(_ parent: HtmlElement) -> [Block] {
        limitNesting(parent)
        return blocksIn(parent)
    }

    /// 套到第 `maxNesting` 层还有里层元素的，那一层只留文字
    private func limitNesting(_ root: HtmlElement) {
        var level = [root]
        for _ in 0..<maxNesting { level = level.flatMap(\.childElements) }
        for element in level where !element.childElements.isEmpty { _ = try? element.text(element.plainText) }
    }

    private func blocksIn(_ parent: HtmlElement) -> [Block] { parseNodes(parent.getChildNodes()) }

    private func parseNodes(_ nodes: [HtmlNode]) -> [Block] {
        let flow = Flow()
        for node in nodes { walkBlock(node, flow) }
        return flow.finish()
    }

    private func walkBlock(_ node: HtmlNode, _ flow: Flow) {
        guard let element = node as? HtmlElement else {
            walkInline(node, InlineStyle(), flow)
            return
        }
        let tag = element.tagName()
        if tag == "p" {
            flow.flush()
            for child in element.getChildNodes() { walkInline(child, InlineStyle(), flow) }
            flow.flush()
        } else if Self.headings.contains(tag) {
            flow.add(.heading(level: Int(tag.dropFirst())!, inlines: inlines(of: element)))
        } else if tag == "ul" || tag == "ol" {
            flow.add(parseList(element))
        } else if tag == "blockquote" {
            flow.add(quoteBlock(blocksIn(element)))
        } else if tag == "pre" {
            flow.add(parseCode(element))
        } else if tag == "table" {
            flow.add(parseTable(element))
        } else if tag == "hr" {
            flow.add(.divider)
        } else if element.hasClass("nsk-magic-tabs") {
            flow.add(parseTabs(element))
        } else if element.hasClass("markdown-alert") {
            flow.add(parseAlert(element))
        } else if tag == "details" {
            flow.add(parseDetails(element))
        } else if Self.containers.contains(tag) {
            for child in element.getChildNodes() { walkBlock(child, flow) }
        } else {
            walkInline(element, InlineStyle(), flow)
        }
    }

    private func walkInline(_ node: HtmlNode, _ style: InlineStyle, _ flow: Flow) {
        if let text = node as? HtmlTextNode {
            flow.text(style.apply(text.text()))
            return
        }
        guard let element = node as? HtmlElement else { return }
        switch element.tagName() {
        case "br": flow.add(.lineBreak)
        case "strong", "b": walkChildren(element, style.with(\.bold), flow)
        case "em", "i": walkChildren(element, style.with(\.italic), flow)
        case "del", "s": walkChildren(element, style.with(\.strike), flow)
        case "code": walkChildren(element, style.with(\.code), flow)
        case "a": walkLink(element, style, flow)
        case "img": walkImage(element, flow)
        case "video": if element.hasClass("sticker") { walkVideoSticker(element, flow) }
        case "iframe": flow.add(.link(text: element.absoluteUrl("src"), url: element.absoluteUrl("src")))
        default: walkChildren(element, style, flow)
        }
    }

    private func walkChildren(_ element: HtmlElement, _ style: InlineStyle, _ flow: Flow) {
        for child in element.getChildNodes() { walkInline(child, style, flow) }
    }

    private func walkLink(_ link: HtmlElement, _ style: InlineStyle, _ flow: Flow) {
        let appLink = link.attribute("data-href")
        if let id = Votes.linkId(appLink) {
            flow.add(.vote(id: id))
            return
        }
        if let code = ReceiveCodes.parse(appLink) {
            flow.add(.receive(code))
            return
        }
        let href = link.attribute("href")
        let text = link.plainText
        let floor = Posts.link(href).flatMap { $0.postId == postId ? $0.floor : nil }
        let children = link.getChildNodes()
        if children.count == 1, children[0] is HtmlElement, link.first("img") != nil {
            walkChildren(link, style, flow)
        } else if SiteLinks.path(href)?.hasPrefix(mentionPath) == true {
            flow.add(.mention(name: String(text.trimmingPrefix("@"))))
        } else if let floor, text == "#\(floor)" {
            flow.add(.floorLink(floor: floor))
        } else if href.hasPrefix(Self.jumpPath) {
            let target = String(href.dropFirst(Self.jumpPath.count))
            flow.add(.link(text: text, url: target.formURLDecoded ?? target))
        } else {
            flow.add(.link(text: text, url: link.absoluteUrl("href").nonEmpty ?? href))
        }
    }

    /// 视频表情，认不出来的留一个文字占住位置
    private func walkVideoSticker(_ video: HtmlElement, _ flow: Flow) {
        if let sticker = Stickers.video(video.all("source").map { $0.absoluteUrl("src") }) {
            flow.add(.sticker(sticker))
        } else {
            flow.text(InlineText(unknownStickerText))
        }
    }

    private func walkImage(_ image: HtmlElement, _ flow: Flow) {
        let url = image.absoluteUrl("src")
        if image.hasClass("sticker") {
            flow.add(.sticker(Stickers.image(url)))
        } else {
            flow.add(.image(url: url, alt: image.attribute("alt")))
        }
    }

    private func inlines(of element: HtmlElement) -> [Inline] {
        let flow = Flow()
        walkChildren(element, InlineStyle(), flow)
        return flow.finish().flatMap { block -> [Inline] in
            if case .paragraph(let inlines) = block { return inlines }
            return []
        }
    }

    private func parseList(_ list: HtmlElement) -> Block {
        .bullets(start: list.tagName() == "ol" ? Int(list.attribute("start")) ?? 1 : nil, items: list.childElements.filter { $0.tagName() == "li" }.map(blocksIn))
    }

    private func parseCode(_ pre: HtmlElement) -> Block {
        let code = (pre.first("code") ?? pre).copy() as! HtmlElement
        let language = code.classes.first { $0.hasPrefix("language-") }.map { String($0.dropFirst("language-".count)) }
        for span in code.all("span[data-ansicode]") {
            let character = Int(span.attribute("data-ansicode")).flatMap { Unicode.Scalar(UInt32(clamping: $0)) }.map { String($0) } ?? ""
            try? span.replaceWith(HtmlTextNode(character, nil))
        }
        let runs = language == terminalLanguage
            ? AnsiParser.parse(code.wholeText.trimmingTrailingNewlines)
            : CodeHighlight.parse(code)
        return .code(CodeBlock(language: language, runs: runs))
    }

    private func parseTable(_ table: HtmlElement) -> Block {
        .table(rows: table.all("tr").map { row in
            row.childElements.filter { $0.tagName() == "th" || $0.tagName() == "td" }
                .map { cell in TableCell(blocks: blocksIn(cell), header: cell.tagName() == "th") }
        })
    }

    private func parseTabs(_ tabs: HtmlElement) -> Block {
        .tabs(tabs.childElements.filter { $0.hasClass("nsk-magic-tab-title") }.map { title in
            let body = title.nextSibling.flatMap { $0.hasClass("nsk-magic-tab-body") ? $0 : nil }
            return ContentTab(title: title.plainText, blocks: body.map(blocksIn) ?? [])
        })
    }

    /// 提示块：站点生成 `div.markdown-alert-类型`，能折叠的是 `details.markdown-alert-类型`（展开的带 open），第一个孩子是标题，后面是内容
    private func parseAlert(_ alert: HtmlElement) -> Block {
        let title = alert.childElements.first { $0.hasClass("markdown-alert-title") }
        let fold: AlertFold = if alert.tagName() != "details" { .fixed } else if alert.hasAttr("open") { .open } else { .closed }
        return .alert(Alert(
            kind: AlertKind.allCases.first { alert.hasClass("markdown-alert-\($0.key)") } ?? .note,
            title: title?.plainText.trimmed ?? "",
            fold: fold,
            blocks: parseNodes(alert.getChildNodes().filter { $0 !== title })
        ))
    }

    /// 折叠块：站点生成 `<details><summary>标题</summary>内容</details>`
    private func parseDetails(_ details: HtmlElement) -> Block {
        let summary = details.childElements.first { $0.tagName() == "summary" }
        return .details(
            summary: summary?.plainText.trimmed ?? "",
            open: details.hasAttr("open"),
            blocks: parseNodes(details.getChildNodes().filter { $0 !== summary })
        )
    }

    private struct InlineStyle {
        var bold = false
        var italic = false
        var strike = false
        var code = false

        func with(_ key: WritableKeyPath<InlineStyle, Bool>) -> InlineStyle {
            var style = self
            style[keyPath: key] = true
            return style
        }

        func apply(_ text: String) -> InlineText { InlineText(text, bold: bold, italic: italic, strike: strike, code: code) }
    }

    /// 收集连续的段落内容，遇到块级内容时结束当前段落
    private final class Flow {
        private var blocks: [Block] = []
        private var inlines: [Inline] = []

        func text(_ text: InlineText) {
            let atLineStart = inlines.isEmpty || inlines.last == .lineBreak
            var content = text
            if atLineStart {
                content.text = text.text.trimmedStart
            }
            if !content.text.isEmpty {
                inlines.append(.text(content))
            }
        }

        func add(_ inline: Inline) {
            inlines.append(inline)
        }

        func add(_ block: Block) {
            flush()
            blocks.append(block)
        }

        func flush() {
            var content = inlines.trimLeadingBlank()
            while let last = content.last, last.isBlank { content.removeLast() }
            if !content.isEmpty {
                blocks.append(.paragraph(content))
            }
            inlines.removeAll()
        }

        func finish() -> [Block] {
            flush()
            return blocks
        }
    }
}
