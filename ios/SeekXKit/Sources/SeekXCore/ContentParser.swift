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

/// 代码里一个词是哪一类：站点用 highlight.js 给帖子里的代码标了记号，网页的样式表按这几类上色，同一类一种颜色（2026-11-23 核对网页，配色是 Atom One）
public enum CodeToken: Hashable, Sendable {
    /// 注释、引文
    case comment
    /// 关键字
    case keyword
    /// 标签名、章节标题、删掉的行
    case tag
    /// true、null 这类字面量
    case literal
    /// 字符串、正则、加上的行
    case string
    /// 键名、变量、类型、数字
    case variable
    /// 函数名、列表符号、链接、元信息
    case title
    /// 内置的函数和类型、类名
    case builtIn
}

/// 读站点代码块里 highlight.js 的记号（`hljs-` 开头的 class），把代码切成带种类的文字段，照网页样式表的规则：
/// 记号套着记号时里面的说了算；参数、运算符这些网页不上色的记号跟着外面的；斜体、加粗、下划线往里传
enum CodeHighlight {
    private static let markPrefix = "hljs-"

    /// 记号对应的种类，照网页样式表里每种颜色那条规则列出的记号
    private static let tokens: [String: CodeToken] = {
        let groups: [(CodeToken, [String])] = [
            (.comment, ["comment", "quote"]),
            (.keyword, ["keyword", "doctag", "formula"]),
            (.tag, ["name", "section", "selector-tag", "deletion", "subst"]),
            (.literal, ["literal"]),
            (.string, ["string", "regexp", "addition", "attribute"]),
            (.variable, ["attr", "variable", "template-variable", "type", "number", "selector-class", "selector-attr", "selector-pseudo"]),
            (.title, ["title", "symbol", "bullet", "link", "meta", "selector-id"]),
            (.builtIn, ["built_in"]),
        ]
        var map: [String: CodeToken] = [:]
        for (token, marks) in groups {
            for mark in marks { map[mark] = token }
        }
        return map
    }()

    /// 网页上是斜体的记号
    private static let italicMarks: Set<String> = ["comment", "quote", "emphasis"]
    /// 网页上加粗的记号
    private static let boldMark = "strong"
    /// 网页上带下划线的记号
    private static let underlineMark = "link"
    /// 类名：title 带着 class_（`hljs-title class_`）或者在 class 记号里面时，网页用内置类型的颜色
    private static let titleMark = "title"
    private static let classNameMark = "class_"
    private static let classMark = "class"

    /// 一段文字所在的位置套着的记号叠出来的样子
    private struct Style {
        var token: CodeToken?
        var italic = false
        var bold = false
        var underline = false
        var inClass = false

        func inside(_ classes: [String]) -> Style {
            guard let mark = classes.first(where: { $0.hasPrefix(markPrefix) }).map({ String($0.dropFirst(markPrefix.count)) }) else {
                return self
            }
            let className = mark == titleMark && (classes.contains(classNameMark) || inClass)
            return Style(
                token: className ? .builtIn : tokens[mark] ?? token,
                italic: italic || italicMarks.contains(mark),
                bold: bold || mark == boldMark,
                underline: underline || mark == underlineMark,
                inClass: inClass || mark == classMark
            )
        }
    }

    static func parse(_ code: HtmlElement) -> [CodeRun] {
        var runs: [CodeRun] = []
        collect(code, Style(), &runs)
        return trimEnd(runs)
    }

    private static func collect(_ parent: HtmlElement, _ style: Style, _ runs: inout [CodeRun]) {
        for node in parent.getChildNodes() {
            if let text = node as? HtmlTextNode {
                append(&runs, CodeRun(text: text.getWholeText(), bold: style.bold, italic: style.italic, underline: style.underline, token: style.token))
            } else if let element = node as? HtmlElement {
                collect(element, style.inside(element.classes), &runs)
            }
        }
    }

    /// 和前一段样子一样就接在它后面
    private static func append(_ runs: inout [CodeRun], _ run: CodeRun) {
        if run.text.isEmpty { return }
        if var last = runs.last {
            var probe = last
            probe.text = run.text
            if probe == run {
                last.text += run.text
                runs[runs.count - 1] = last
                return
            }
        }
        runs.append(run)
    }

    /// 去掉最后的换行：markdown-it 转出来的代码最后总带一个
    private static func trimEnd(_ runs: [CodeRun]) -> [CodeRun] {
        var runs = runs
        while var last = runs.last {
            let text = last.text.trimmingTrailingNewlines
            if !text.isEmpty {
                last.text = text
                runs[runs.count - 1] = last
                break
            }
            runs.removeLast()
        }
        return runs
    }
}

/// 把带终端控制符的文字解析成带样式的文字段：文字颜色、背景色、加粗、斜体、下划线
enum AnsiParser {
    private static let escape: UInt16 = 0x1B
    private static let standard = [
        0x2E3436, 0xCC4B4B, 0x4E9A06, 0xC4A000, 0x4A86C8, 0xAD6FA8, 0x06989A, 0xD3D7CF,
        0x777A75, 0xEF6464, 0x8AE234, 0xFCE94F, 0x729FCF, 0xCF9FCA, 0x34E2E2, 0xEEEEEC,
    ]

    /// 颜色编号和红绿蓝每一份的范围
    private static let colorRange = 0...255

    private struct Style {
        var rgb: Int?
        var background: Int?
        var bold = false
        var italic = false
        var underline = false
    }

    static func parse(_ text: String) -> [CodeRun] {
        let units = Array(text.utf16)
        var runs: [CodeRun] = []
        var current: [UInt16] = []
        var style = Style()
        var index = 0

        func flush() {
            if !current.isEmpty {
                runs.append(CodeRun(text: String(decoding: current, as: UTF16.self), rgb: style.rgb, background: style.background,
                                    bold: style.bold, italic: style.italic, underline: style.underline))
            }
            current.removeAll()
        }

        while index < units.count {
            let char = units[index]
            if char == escape {
                let end = sequenceEnd(units, index)
                if units[safe: index + 1] == UInt16(ascii: "[") && units[safe: end - 1] == UInt16(ascii: "m") {
                    flush()
                    style = applySgr(String(decoding: units[(index + 2)..<(end - 1)], as: UTF16.self), style)
                }
                index = end
            } else if char == UInt16(ascii: "\r") {
                if units[safe: index + 1] != UInt16(ascii: "\n") { current.append(UInt16(ascii: "\n")) }
                index += 1
            } else {
                current.append(char)
                index += 1
            }
        }
        flush()
        return runs
    }

    private static func sequenceEnd(_ units: [UInt16], _ start: Int) -> Int {
        if units[safe: start + 1] != UInt16(ascii: "[") { return min(start + 2, units.count) }
        var index = start + 2
        while index < units.count && !(UInt16(ascii: "@")...UInt16(ascii: "~")).contains(units[index]) { index += 1 }
        return min(index + 1, units.count)
    }

    private static func applySgr(_ params: String, _ start: Style) -> Style {
        let codes = params.split(separator: ";", omittingEmptySubsequences: false).map { Int($0) ?? 0 }
        var style = start
        var index = 0
        while index < codes.count {
            let code = codes[index]
            switch code {
            case 0: style = Style()
            case 1: style.bold = true
            case 3: style.italic = true
            case 4: style.underline = true
            case 22: style.bold = false
            case 23: style.italic = false
            case 24: style.underline = false
            case 39: style.rgb = nil
            case 49: style.background = nil
            case 30...37: style.rgb = standard[code - 30]
            case 90...97: style.rgb = standard[code - 90 + 8]
            case 40...47: style.background = standard[code - 40]
            case 100...107: style.background = standard[code - 100 + 8]
            case 38, 48:
                let (color, used) = extendedColor(codes, index + 1)
                if code == 38 { style.rgb = color } else { style.background = color }
                index += used
            default: break
            }
            index += 1
        }
        return style
    }

    /// 读取 5;n 和 2;r;g;b 两种扩展颜色，返回颜色（编号不在 0 到 255 里的不是颜色，为 nil）和用掉的参数个数
    private static func extendedColor(_ codes: [Int], _ start: Int) -> (Int?, Int) {
        switch codes[safe: start] {
        case 5: return (codes[safe: start + 1].flatMap { colorRange.contains($0) ? palette256($0) : nil }, 2)
        case 2:
            let rgb = (0..<3).map { codes[safe: start + 1 + $0] ?? 0 }
            return (rgb.allSatisfy(colorRange.contains) ? (rgb[0] << 16) | (rgb[1] << 8) | rgb[2] : nil, 4)
        default: return (nil, 0)
        }
    }

    private static func palette256(_ code: Int) -> Int {
        switch code {
        case 0...15: return standard[code]
        case 16...231:
            let value = code - 16
            func level(_ step: Int) -> Int { step == 0 ? 0 : 55 + step * 40 }
            return (level(value / 36) << 16) | (level(value / 6 % 6) << 8) | level(value % 6)
        default:
            let gray = 8 + (code - 232) * 10
            return (gray << 16) | (gray << 8) | gray
        }
    }
}
