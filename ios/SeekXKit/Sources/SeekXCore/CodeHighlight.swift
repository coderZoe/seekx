internal import SwiftSoup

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
