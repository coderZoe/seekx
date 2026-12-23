import Foundation

/// 输入框里的文字和选中范围，位置按 UTF-16 码元算（和 UITextView 的 NSRange 一样）；start 等于 end 时是光标的位置
public struct EditorText: Hashable, Sendable {
    public let text: String
    public let start: Int
    public let end: Int

    public init(text: String, start: Int, end: Int) {
        self.text = text
        self.start = start
        self.end = end
    }

    public var selection: NSRange { NSRange(location: start, length: end - start) }
}

/// 网页编辑器工具栏上改写文字的按钮；details、tabs 是 NodeSeek X 脚本加的折叠块和标签页，站点的帖子认这两种写法；inlineCode 是签名这种只有一行的地方用的行内代码
public enum Format: Hashable, Sendable, CaseIterable {
    case bold, italic, strike, heading, quote, bullets, numbers, link, image, code, inlineCode, table, divider, details, tabs
}

/// 工具栏按钮写入的内容，和网页编辑器一致；没选中文字时把光标放在标记中间
enum Formatting {
    private static let urlPlaceholder = "https://"
    private static let headingPattern = UTF16Regex("^(#+) ")
    private static let quotePattern = UTF16Regex("^> ")
    private static let bulletPattern = UTF16Regex("^- ")
    private static let numberPattern = UTF16Regex("^\\d+\\. ")
    private static let table = "\n|表头A|表头B|\n|---|---|\n|内容A|内容B|\n\n"
    private static let divider = "\n---\n"
    private static let foldTitle = "折叠标题"
    private static let foldBody = "内容"
    private static let tabItems = [("标签一", "内容一"), ("标签二", "内容二")]

    static func apply(_ edit: EditorText, _ format: Format) -> EditorText {
        switch format {
        case .bold: surround(edit, "**")
        case .italic: surround(edit, "*")
        case .strike: surround(edit, "~~")
        case .code: surround(edit, "\n```\n", "\n```\n")
        case .inlineCode: surround(edit, "`")
        case .link: link(edit, "[", "link text")
        case .image: link(edit, "![", "image")
        case .heading: heading(edit)
        case .quote: toggleLines(edit, quotePattern) { _ in "> " }
        case .bullets: toggleLines(edit, bulletPattern) { _ in "- " }
        case .numbers: toggleLines(edit, numberPattern) { "\($0 + 1). " }
        case .table: insertAtCursor(edit, table)
        case .divider: insertAtCursor(edit, divider)
        case .details: details(edit)
        case .tabs: tabs(edit)
        }
    }

    /// 提示块：`> [!类型]`，能折叠的后面带 + 或 -，下一行 `> `，光标停在这里；选中了文字就一行行放进块里，并保持选中
    static func alert(_ edit: EditorText, kind: AlertKind, fold: AlertFold) -> EditorText {
        let sign = switch fold {
        case .fixed: ""
        case .open: "+"
        case .closed: "-"
        }
        let head = "> [!\(kind.key)]\(sign)\n"
        let selected = substring(edit.text, edit.start, edit.end)
        let body = selected.isEmpty
            ? "> "
            : selected.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map { "> \($0)" }.joined(separator: "\n")
        let headLength = head.utf16.count
        let bodyLength = body.utf16.count
        return block(edit, head + body, headLength + (selected.isEmpty ? bodyLength : 0), headLength + bodyLength)
    }

    /// 折叠块：选中"折叠标题"，接着打字就换成自己的标题；选中了文字就把它们当内容
    private static func details(_ edit: EditorText) -> EditorText {
        let body = substring(edit.text, edit.start, edit.end).nonEmpty ?? foldBody
        let head = "::: details "
        return block(edit, "\(head)\(foldTitle)\n\(body)\n:::", head.utf16.count, head.utf16.count + foldTitle.utf16.count)
    }

    /// 标签页：两个标签，外面一层四个冒号、里面每个标签三个冒号，选中第一个标签名
    private static func tabs(_ edit: EditorText) -> EditorText {
        let head = ":::: tabs\n::: tab-item "
        let snippet = ":::: tabs\n" + tabItems.map { "::: tab-item \($0.0)\n\($0.1)\n:::" }.joined(separator: "\n") + "\n::::"
        return block(edit, snippet, head.utf16.count, head.utf16.count + tabItems[0].0.utf16.count)
    }

    /// 一整块内容替换选中的文字，前后各空一行；selectStart、selectEnd 是插入后在这一块里选中的范围，两者相等时是光标
    private static func block(_ edit: EditorText, _ snippet: String, _ selectStart: Int, _ selectEnd: Int) -> EditorText {
        let ns = edit.text as NSString
        let before = ns.substring(to: edit.start)
        let after = ns.substring(from: edit.end)
        let lead = before.isEmpty ? 0 : max(2 - before.reversed().prefix(while: { $0 == "\n" }).count, 0)
        let trail = after.isEmpty ? 0 : max(2 - after.prefix(while: { $0 == "\n" }).count, 0)
        let offset = before.utf16.count + lead
        let text = before + String(repeating: "\n", count: lead) + snippet + String(repeating: "\n", count: trail) + after
        return EditorText(text: text, start: offset + selectStart, end: offset + selectEnd)
    }

    /// 用一段内容替换选中的文字，光标放在它后面。表情和上传的图片这样插入
    static func insert(_ edit: EditorText, _ snippet: String) -> EditorText {
        let text = replacing(edit.text, edit.start, edit.end, with: snippet)
        let cursor = edit.start + snippet.utf16.count
        return EditorText(text: text, start: cursor, end: cursor)
    }

    /// 用标记包住选中的文字并保持选中；没选中时插入一对标记，光标放在中间
    private static func surround(_ edit: EditorText, _ prefix: String, _ suffix: String? = nil) -> EditorText {
        let selected = substring(edit.text, edit.start, edit.end)
        let text = replacing(edit.text, edit.start, edit.end, with: prefix + selected + (suffix ?? prefix))
        let start = edit.start + prefix.utf16.count
        return EditorText(text: text, start: start, end: start + selected.utf16.count)
    }

    /// 链接和图片：文字是选中的内容或者占位文字，选中网址部分，接着就能输入网址
    private static func link(_ edit: EditorText, _ prefix: String, _ placeholder: String) -> EditorText {
        let label = substring(edit.text, edit.start, edit.end).nonEmpty ?? placeholder
        let text = replacing(edit.text, edit.start, edit.end, with: "\(prefix)\(label)](\(urlPlaceholder))")
        let urlStart = edit.start + prefix.utf16.count + label.utf16.count + 2
        return EditorText(text: text, start: urlStart, end: urlStart + urlPlaceholder.utf16.count)
    }

    /// 光标所在行在"# "、"## "、没有标题之间切换
    private static func heading(_ edit: EditorText) -> EditorText {
        let start = lineStart(edit.text, edit.start)
        let current = headingPattern.firstMatch(in: (edit.text as NSString).substring(from: start))?.value
        let next = switch current?.trimmed.count {
        case nil: "# "
        case 1: "## "
        default: ""
        }
        return replaceHead(edit, start, current ?? "", next)
    }

    /// 给选中的每一行加上或去掉行首标记（没选中时只改光标所在行）：有一行已经带着就全部去掉，否则全部加上；head 按行号生成
    private static func toggleLines(_ edit: EditorText, _ pattern: UTF16Regex, _ head: (Int) -> String) -> EditorText {
        let first = lineStart(edit.text, edit.start)
        let last = lineEnd(edit.text, edit.end)
        let lines = substring(edit.text, first, last).components(separatedBy: "\n")
        let remove = lines.contains { pattern.contains(in: $0) }
        let changed = lines.enumerated().map { index, line in
            let bare = pattern.firstMatch(in: line).map { $0.textAfter } ?? line
            return remove ? bare : head(index) + bare
        }.joined(separator: "\n")
        let text = replacing(edit.text, first, last, with: changed)
        let changedLength = changed.utf16.count
        if edit.start == edit.end {
            let cursor = min(max(edit.start + changedLength - (last - first), first), first + changedLength)
            return EditorText(text: text, start: cursor, end: cursor)
        }
        return EditorText(text: text, start: first, end: first + changedLength)
    }

    private static func replaceHead(_ edit: EditorText, _ lineStart: Int, _ current: String, _ next: String) -> EditorText {
        let currentLength = current.utf16.count
        let text = replacing(edit.text, lineStart, lineStart + currentLength, with: next)
        let shift = next.utf16.count - currentLength
        func moved(_ position: Int) -> Int { position < lineStart + currentLength ? lineStart + next.utf16.count : position + shift }
        return EditorText(text: text, start: moved(edit.start), end: moved(edit.end))
    }

    /// 表格和分割线插在光标处，替换选中的文字
    private static func insertAtCursor(_ edit: EditorText, _ snippet: String) -> EditorText {
        insert(EditorText(text: edit.text, start: edit.end, end: edit.end), snippet)
    }

    private static func substring(_ text: String, _ start: Int, _ end: Int) -> String {
        (text as NSString).substring(with: NSRange(location: start, length: end - start))
    }

    private static func replacing(_ text: String, _ start: Int, _ end: Int, with replacement: String) -> String {
        (text as NSString).replacingCharacters(in: NSRange(location: start, length: end - start), with: replacement)
    }

    /// position 所在行的开头
    private static func lineStart(_ text: String, _ position: Int) -> Int {
        guard position > 0 else { return 0 }
        let found = (text as NSString).range(of: "\n", options: [.literal, .backwards], range: NSRange(location: 0, length: position))
        return found.location == NSNotFound ? 0 : found.location + 1
    }

    /// position 所在行的末尾（换行之前）
    private static func lineEnd(_ text: String, _ position: Int) -> Int {
        let ns = text as NSString
        let found = ns.range(of: "\n", options: .literal, range: NSRange(location: position, length: ns.length - position))
        return found.location == NSNotFound ? ns.length : found.location
    }
}
