import Foundation

/// 草稿里"回复""引用"按钮写进去的一段，编辑框把它显示成标签和卡片；range 是它在草稿里的位置（UTF-16，和输入框用的一样），不含后面的空格和换行
public enum DraftMark: Hashable, Sendable {
    /// 回复标记：@名字 [#楼层](链接)
    case reply(range: NSRange, name: String, floor: Int)
    /// 引用块：第一行是回复标记加发布时间，下面每行是 "> 原文"；removeEnd 是去掉这块时删到哪里，连同引用按钮写在后面的空行
    case quote(range: NSRange, quote: FloorQuote, removeEnd: Int)

    public var range: NSRange {
        switch self {
        case .reply(let range, _, _), .quote(let range, _, _): range
        }
    }
}

/// 回复草稿的规则：站点只有一个编辑框，"回复"和"引用"按钮都是往草稿里追加内容
enum Draft {
    /// 引用按钮写完引用块后跟的换行数，[separated] 让下一段和它隔一个空行
    private static let quoteTrailingNewlines = 2

    /// 草稿里指向帖子 postId 的回复标记和引用块，按位置先后；引用块第一行里的回复标记属于引用块
    static func marks(_ text: String, postId: Int) -> [DraftMark] {
        let replyMark = replyMarkPattern(postId)
        let quotes = quoteBlocks(text, postId: postId, head: UTF16Regex("> \(replyMark) ?\(quoteTimePrefix).*"))
        let replies = UTF16Regex(replyMark).matches(in: text)
            .filter { match in !quotes.contains { NSLocationInRange(match.start, $0.range) } }
            .compactMap { match -> DraftMark? in
                guard let name = match.group(1), let floor = match.group(2).flatMap({ Int($0) }) else { return nil }
                return .reply(range: NSRange(location: match.start, length: match.end - match.start), name: name, floor: floor)
            }
        return (quotes + replies).sorted { $0.range.location < $1.range.location }
    }

    /// 引用块：第一行是引用按钮写的样子（head），连同后面以 ">" 开头的行；整块照帖子 postId 正文的规则解析，是楼层引用才算
    private static func quoteBlocks(_ text: String, postId: Int, head: UTF16Regex) -> [DraftMark] {
        let ns = text as NSString
        let lines = lineRanges(ns)
        var blocks: [DraftMark] = []
        var index = 0
        while index < lines.count {
            guard head.wholeMatch(in: ns.substring(with: lines[index])) != nil else {
                index += 1
                continue
            }
            var next = index + 1
            while next < lines.count && ns.substring(with: lines[next]).hasPrefix(">") { next += 1 }
            let start = lines[index].location
            let end = NSMaxRange(lines[next - 1])
            let blocksInQuote = Markdown.postBlocks(ns.substring(with: NSRange(location: start, length: end - start)), postId: postId)
            if blocksInQuote.count == 1, case .floorQuote(let quote) = blocksInQuote[0] {
                var removeEnd = end
                for _ in 0..<quoteTrailingNewlines where removeEnd < ns.length && ns.character(at: removeEnd) == UInt16(ascii: "\n") {
                    removeEnd += 1
                }
                blocks.append(.quote(range: NSRange(location: start, length: end - start), quote: quote, removeEnd: removeEnd))
            }
            index = next
        }
        return blocks
    }

    /// "回复"按钮写入的、指向帖子 postId 某一层的标记：@名字 [#楼层](链接)，名字和楼层是第一、二组
    private static func replyMarkPattern(_ postId: Int) -> String {
        "@([^\\s\\[\\]()]+) \\[#(\\d+)]\\(" + NSRegularExpression.escapedPattern(for: NodeSeek.baseUrl) + "/post-\(postId)-\\d+#\\d+\\)"
    }

    /// 每一行的位置，不含换行
    private static func lineRanges(_ text: NSString) -> [NSRange] {
        var ranges: [NSRange] = []
        var start = 0
        while start <= text.length {
            let newline = text.range(of: "\n", options: .literal, range: NSRange(location: start, length: text.length - start))
            let end = newline.location == NSNotFound ? text.length : newline.location
            ranges.append(NSRange(location: start, length: end - start))
            start = end + 1
        }
        return ranges
    }

    /// 追加回复标记，已经以这个标记结尾时不重复
    static func withReply(_ draft: String, postId: Int, floor: Int, name: String) -> String {
        let mark = replyMark(postId: postId, floor: floor, name: name)
        return draft.hasSuffix(mark) ? draft : draft + mark
    }

    /// 追加引用：头部是回复标记和发布时间，下面是原文的每一行；这一层要有作者名字
    static func withQuote(_ draft: String, postId: Int, comment: Comment, zone: TimeZone) -> String {
        guard let name = comment.author.user.name else { preconditionFailure("引用的楼层要有作者名字") }
        let edited = comment.editedAt.map { quoteEditPrefix + SiteTime.text($0, zone: zone) } ?? ""
        let created = comment.createdAt.map { SiteTime.text($0, zone: zone) } ?? ""
        let head = "> \(replyMark(postId: postId, floor: comment.floor, name: name))\(quoteTimePrefix)\(created)\(edited)"
        let body = comment.markdown.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map { "> \($0)" }.joined(separator: "\n")
        return "\(separated(draft))\(head)\n\(body)\n\n"
    }

    /// 站点"回复"按钮写入的标记
    static func replyMark(postId: Int, floor: Int, name: String) -> String {
        "@\(name) [#\(floor)](\(NodeSeek.baseUrl + Posts.floorPath(postId: postId, floor: floor))) "
    }

    /// 草稿已有内容时，新内容和它隔一个空行
    private static func separated(_ draft: String) -> String {
        if draft.isEmpty || draft.hasSuffix("\n\n") { return draft }
        return draft.hasSuffix("\n") ? draft + "\n" : draft + "\n\n"
    }
}
