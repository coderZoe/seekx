internal import CommonMark
import Foundation
internal import SwiftSoup

/// 把 Markdown 转成内容块，和网页的 markdown-it 设置一致：单个换行算换行，不解析原始 HTML，表情短代码显示成表情；
/// 帖子和回复另外认 `PostSyntax` 的写法、照网页把网址和 @名字 变成链接（`Linkify`）、nsapp: 链接照网页写进 data-href（`NsappLinks`）
enum Markdown {
    private static let shortCode = UTF16Regex(":([a-z]+\\d*):")
    private static let plain = Converter(extensions: [TablesExtension(), StrikethroughExtension()])
    private static let post = Converter(extensions: [TablesExtension(), StrikethroughExtension(), PostSyntax(), Linkify(), NsappLinks()])

    /// 私信、系统通知、用户主页的说明
    static func blocks(_ text: String) -> [Block] { plain.blocks(text, postId: nil).map(withStickers) }

    /// 帖子和回复，postId 是内容所在的帖子，指向它某一层的链接认成楼层链接，不在帖子里时为 nil
    static func postBlocks(_ text: String, postId: Int?) -> [Block] { post.blocks(text, postId: postId).map(withStickers) }

    /// 不带插件转成的网页，和网页脚本里 markdown-it 转出来的一样，用来照网页做检查
    static func html(_ text: String) -> String { plain.html(text) }

    /// 没开 Markdown 的消息原样显示，只保留换行
    static func plainBlocks(_ text: String) -> [Block] {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let inlines = lines.enumerated().flatMap { index, line -> [Inline] in
            let content: [Inline] = line.isEmpty ? [] : [.plain(String(line))]
            return index == 0 ? content : [.lineBreak] + content
        }
        return [.paragraph(inlines)]
    }

    /// 一套 Markdown 规则：转成 HTML，再照解析站点正文的办法解析
    private struct Converter {
        let parser: CommonMark.Parser
        let renderer: HtmlRenderer

        init(extensions: [Extension]) {
            parser = CommonMark.Parser(extensions: extensions)
            renderer = HtmlRenderer(softbreak: "<br />", escapeHtml: true, sanitizeUrls: true, extensions: extensions)
        }

        func html(_ text: String) -> String { renderer.render(parser.parse(text)) }

        func blocks(_ text: String, postId: Int?) -> [Block] {
            guard let body = Html.parse(html(text))?.body() else { return [] }
            return ContentParser(postId: postId).parseBlocks(body)
        }
    }

    private static func withStickers(_ block: Block) -> Block {
        switch block {
        case .paragraph(let inlines): .paragraph(inlines.flatMap(withStickers))
        case .heading(let level, let inlines): .heading(level: level, inlines: inlines.flatMap(withStickers))
        case .bullets(let start, let items): .bullets(start: start, items: items.map { $0.map(withStickers) })
        case .quote(let blocks): .quote(blocks.map(withStickers))
        case .floorQuote(let quote): .floorQuote(FloorQuote(floor: quote.floor, name: quote.name, time: quote.time, blocks: quote.blocks.map(withStickers)))
        case .table(let rows): .table(rows: rows.map { $0.map { TableCell(blocks: $0.blocks.map(withStickers), header: $0.header) } })
        case .tabs(let tabs): .tabs(tabs.map { ContentTab(title: $0.title, blocks: $0.blocks.map(withStickers)) })
        case .alert(let alert): .alert(Alert(kind: alert.kind, title: alert.title, fold: alert.fold, blocks: alert.blocks.map(withStickers)))
        case .details(let summary, let open, let blocks): .details(summary: summary, open: open, blocks: blocks.map(withStickers))
        case .code, .image, .vote, .receive, .divider: block
        }
    }

    /// 文字里的 :ac01: 这样的短代码换成表情，行内代码里的不换
    private static func withStickers(_ inline: Inline) -> [Inline] {
        guard case .text(let text) = inline, !text.code else { return [inline] }
        let ns = text.text as NSString
        /// 同样样式的一段字
        func piece(_ range: NSRange) -> Inline {
            var piece = text
            piece.text = ns.substring(with: range)
            return .text(piece)
        }
        var result: [Inline] = []
        var rest = 0
        for match in shortCode.matches(in: text.text) {
            guard let sticker = Stickers.inline(match.group(1) ?? "") else { continue }
            if match.start > rest {
                result.append(piece(NSRange(location: rest, length: match.start - rest)))
            }
            result.append(sticker)
            rest = match.end
        }
        if rest < ns.length {
            result.append(piece(NSRange(location: rest, length: ns.length - rest)))
        }
        return result
    }
}
