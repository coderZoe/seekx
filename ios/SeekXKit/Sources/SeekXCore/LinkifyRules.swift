import Foundation

/// 站点发帖编辑器的 linkify 认链接的规则：照 linkify-it 4.0.1 的 re.js 和 test、match，用编辑器的设置
/// （不认 IP 和 ftp:、mailto:，nsapp: 当 http:，站点的顶级域名表，@名字）；位置都按 UTF-16 码元算，和网页的 JavaScript 一样
enum LinkifyRules {
    /// 认出的一处：schema 是认出它的前缀（不带协议的网址为空），start 到 end 是它在原文里的位置，text 是原文，url 是它指向的地址
    struct Found {
        let schema: String
        let start: Int
        let end: Int
        let text: String
        let url: String
    }

    private static let zpcc = "[\\p{Z}\\p{P}\\p{Cc}]"
    private static let zcc = "[\\p{Z}\\p{Cc}]"
    private static let separators = "[><｜]"
    private static let pseudoLetter = "[^><｜\\p{Z}\\p{P}\\p{Cc}]"
    private static let auth = "(?:(?:(?!\(zcc)|[@/\\[\\]()]).)+@)?"
    private static let port = "(?::(?:6(?:[0-4]\\d{3}|5(?:[0-4]\\d{2}|5(?:[0-2]\\d|3[0-5])))|[1-5]?\\d{1,4}))?"
    private static let hostTerminator = "(?=\\z|\(separators)|\(zpcc))(?!-|_|:\\d|\\.-|\\.(?!\\z|\(zpcc)))"
    private static let path = "(?:[/?#](?:"
        + "(?!\(zcc)|\(separators)|[()\\[\\]{}.,\"'?!\\-;])."
        + "|\\[(?:(?!\(zcc)|\\]).)*\\]"
        + "|\\((?:(?!\(zcc)|[)]).)*\\)"
        + "|\\{(?:(?!\(zcc)|[}]).)*\\}"
        + "|\"(?:(?!\(zcc)|[\"]).)+\""
        + "|'(?:(?!\(zcc)|[']).)+'"
        + "|'(?=\(pseudoLetter)|[-])"
        + "|\\.{2,}[a-zA-Z0-9%/&]"
        + "|\\.(?!\(zcc)|[.]|\\z)"
        + "|-+"
        + "|,(?!\(zcc)|\\z)"
        + "|;(?!\(zcc)|\\z)"
        + "|!+(?!\(zcc)|[!]|\\z)"
        + "|\\?(?!\(zcc)|[?]|\\z)"
        + ")+|/)?"
    private static let xn = "xn--[a-z0-9\\-]{1,59}"
    private static let domainRoot = "(?:\(xn)|\(pseudoLetter){1,63})"
    /// 域名的一级。规则本来是三选一，`xn--` 开头的一级常常有两种都对得上，一串这样的域名对不上时要把每种组合都试一遍，级数每多一级时间翻一倍；
    /// 这里让后两种在第一种已经对得上整级时不再试，认出的一样
    private static let domain = "(?:\(xn)|(?!\(xn)(?!-|\(pseudoLetter)))(?:\(pseudoLetter)|\(pseudoLetter)(?:-|\(pseudoLetter)){0,61}\(pseudoLetter)))"
    private static let host = "(?:(?:(?:(?:\(domain))\\.)*\(domain)))"
    private static let tlds = "\(siteTlds)|\(xn)"

    /// 带前缀的链接从哪里开始：前缀前面是开头，或者不是下划线的空白、标点、控制字符、><｜
    private static let schemas = UTF16Regex("(^|(?!_)(?:\(separators)|\(zpcc)))(http:|https:|//|nsapp:|@)", ignoreCase: true)

    /// 不带协议的网址：前面不能紧挨着 . : / - _ @，后面是站点表里的顶级域名
    private static let fuzzyLink = UTF16Regex(
        "(^|(?![.:/\\-_@])(?:[$+<=>^`|｜]|\(zpcc)))((?![$+<=>^`|｜])(?:(?:(?:\(domain))\\.)+(?:\(tlds)))\(port)\(hostTerminator)\(path))",
        ignoreCase: true
    )

    /// 先粗看一眼有没有可能是不带协议的网址
    private static let fuzzyHint = UTF16Regex("localhost|www\\.|\\.\\d{1,3}\\.|(?:\\.(?:\(tlds))(?:\(zpcc)|>|\\z))", ignoreCase: true)

    /// http:、https:、nsapp: 后面的部分
    private static let httpTail = UTF16Regex("^//\(auth)\(host)\(port)\(hostTerminator)\(path)", ignoreCase: true)

    /// // 后面的部分，不认只有一级的域名
    private static let slashesTail = UTF16Regex("^\(auth)(?:localhost|(?:(?:\(domain))\\.)+\(domainRoot))\(port)\(hostTerminator)\(path)", ignoreCase: true)

    /// @ 后面的名字，照站点编辑器加的那条
    private static let mentionName = UTF16Regex("^[\\u4e00-\\u9fa5a-zA-Z0-9-]{2,15}")

    private static let mentionUrl = NodeSeek.baseUrl + mentionPath

    /// text 里认出的全部链接，按先后；每认出一处，从它后面接着认，开头的规则对接着的那段重新算
    static func match(_ text: String) -> [Found] {
        var found: [Found] = []
        var shift = 0
        var tail = text
        while let hit = first(tail) {
            found.append(Found(schema: hit.schema, start: hit.start + shift, end: hit.end + shift, text: hit.text, url: hit.url))
            tail = (tail as NSString).substring(from: hit.end)
            shift += hit.end
        }
        return found
    }

    /// 最靠前的一处：先找带前缀的，再看不带协议的网址是不是更靠前
    private static func first(_ text: String) -> Found? {
        let length = (text as NSString).length
        guard length > 0 else { return nil }
        var schema = ""
        var start = -1
        var end = -1
        var from = 0
        while from <= length, let search = schemas.firstMatch(in: text, from: from) {
            let name = (search.group(2) ?? "").lowercased()
            let tailLength = validate(text, name, search.end)
            if tailLength > 0 {
                schema = name
                start = search.start + (search.group(1) ?? "").utf16.count
                end = search.end + tailLength
                break
            }
            from = search.end
        }
        if let hint = fuzzyHint.firstMatch(in: text), start < 0 || hint.start < start,
           let link = fuzzyLink.firstMatch(in: text) {
            let linkStart = link.start + (link.group(1) ?? "").utf16.count
            if start < 0 || linkStart < start {
                schema = ""
                start = linkStart
                end = link.end
            }
        }
        guard start >= 0 else { return nil }
        let raw = (text as NSString).substring(with: NSRange(location: start, length: end - start))
        return Found(schema: schema, start: start, end: end, text: raw, url: normalize(schema, raw))
    }

    /// 前缀后面 position 起能接上多长，接不上为 0
    private static func validate(_ text: String, _ schema: String, _ position: Int) -> Int {
        let ns = text as NSString
        switch schema {
        case "http:", "https:", "nsapp:":
            return length(of: httpTail, in: text, at: position)
        case "//":
            let tailLength = length(of: slashesTail, in: text, at: position)
            if tailLength > 0 && position >= 3 {
                let before = ns.character(at: position - 3)
                if before == UInt16(ascii: ":") || before == UInt16(ascii: "/") { return 0 }
            }
            return tailLength
        case "@":
            return mentionLength(text, position)
        default:
            return 0
        }
    }

    /// 站点加的 @ 规则：名字 2 到 15 个字；判断"前面又是 @"时网页的下标用错了地方，照它的写法
    private static func mentionLength(_ text: String, _ position: Int) -> Int {
        let tail = (text as NSString).substring(from: position) as NSString
        guard let name = mentionName.firstMatch(in: tail as String) else { return 0 }
        if position >= 2 && position - 2 < tail.length && tail.character(at: position - 2) == UInt16(ascii: "@") { return 0 }
        return name.end - name.start
    }

    private static func normalize(_ schema: String, _ raw: String) -> String {
        switch schema {
        case "": "http://" + raw
        case "@": mentionUrl + MarkdownUrl.encodeComponent(String(raw.dropFirst()))
        default: raw
        }
    }

    /// 只看 position 后面那段时，从开头能对上多长（这段前面的字规则看不到）
    private static func length(of pattern: UTF16Regex, in text: String, at position: Int) -> Int {
        let tail = (text as NSString).substring(from: position)
        return pattern.prefixMatch(in: tail, at: 0).map { $0.end } ?? 0
    }
}
