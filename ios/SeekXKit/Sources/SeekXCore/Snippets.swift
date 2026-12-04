/// 取出通知里显示的楼层内容
enum Snippets {
    /// 通知里摘一层楼的内容时最多取多少字。通知行最多显示两三行，120 字足够填满，再多也显示不出来
    private static let maxLength = 120
    private static let blockGap = " "

    static func of(_ comment: Comment, title: String) -> FloorSnippet {
        FloorSnippet(title: title, inlines: ownWords(comment.body), targets: targets(comment.body))
    }

    /// 这层自己写的话，不含引用的内容；链接和提及都变成普通文字，只留文字和表情。字数按网页的算法数
    private static func ownWords(_ body: CommentBody) -> [Inline] {
        let inlines = body.sections.ownBlocks().enumerated().flatMap { index, block in snippetInlines(of: block, gap: index > 0) }
        var result: [Inline] = []
        var length = 0
        for (index, inline) in inlines.enumerated() {
            if index > 0 && length >= maxLength { break }
            if case .text(var text) = inline {
                let count = text.text.utf16.count
                text.text = text.text.prefix(utf16: maxLength - length)
                result.append(.text(text))
                length += count
            } else {
                result.append(inline)
            }
        }
        return result
    }

    private static func snippetInlines(of block: Block, gap: Bool) -> [Inline] {
        let inlines = block.inlineText().compactMap(plain)
        return gap && !inlines.isEmpty ? [.plain(blockGap)] + inlines : inlines
    }

    private static func plain(_ inline: Inline) -> Inline? {
        switch inline {
        case .text(var text):
            text.code = false
            return .text(text)
        case .link(let text, _): return .plain(text)
        case .mention(let name): return .plain("@\(name)")
        case .floorLink(let floor): return .plain("#\(floor)")
        case .sticker: return inline
        case .replyMark: return nil
        case .reply(let target): return .plain("@\(target.name) #\(target.floor)")
        case .lineBreak: return .plain(blockGap)
        }
    }

    private static func targets(_ body: CommentBody) -> [SnippetTarget] {
        let quotes = body.sections.flatMap(\.blocks).compactMap { block -> SnippetTarget? in
            guard case .floorQuote(let quote) = block else { return nil }
            return SnippetTarget(floor: quote.floor, name: quote.name, kind: .quote)
        }
        let replies = body.sections.flatMap(\.targets).map { SnippetTarget(floor: $0.floor, name: $0.name, kind: .reply) }
        return (quotes + replies).uniqued(by: \.floor)
    }
}
