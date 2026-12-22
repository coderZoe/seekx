internal import CommonMark
import Foundation

/// 网页发帖编辑器的 markdown-it 开着 linkify：照它把正文字里的网址、@名字换成链接（[LinkifyRules]），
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

/// 链接地址和显示的字的写法，照 markdown-it 用的 mdurl：域名的国际化写法互换，%XX 编码和解码；位置都按 UTF-16 码元算
enum MarkdownUrl {
    /// 这几种协议和没写协议的地址才换域名的写法
    private static let recodedProtocols: Set<String> = ["http:", "https:", "mailto:"]
    private static let protocolPattern = UTF16Regex("^([a-z0-9.+-]+:)", ignoreCase: true)
    private static let percentRun = UTF16Regex("(%[a-fA-F0-9]{2})+")
    /// 写成 ASCII 的国际化域名开头
    private static let acePrefix = "xn--"
    /// 显示时不解开的字
    private static let keepEscaped = Set(";/?:@&=+$,#%".utf16)
    /// 地址里可以直接写的符号，字母和数字之外
    private static let urlSafe = Set(";/?:@&=+$,-_.!~*'()#".utf16)

    /// 链接显示的字：域名里的 xn-- 换回原来的字，%XX 解成字（[keepEscaped] 不解）
    static func text(_ url: String) -> String {
        percentDecode(recodeHost(url) { $0.range(of: acePrefix, options: .caseInsensitive) != nil ? Punycode.toUnicode($0) : $0 })
    }

    /// 链接的地址：域名换成 xn--，不能直接写在地址里的字编成 %XX，已经编过的不再编
    static func href(_ url: String) -> String {
        percentEncode(recodeHost(url) { host in host.unicodeScalars.allSatisfy(\.isASCII) ? host : Punycode.toASCII(host) })
    }

    /// 和网页的 encodeURIComponent 一样编码
    static func encodeComponent(_ text: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.!~*'()")
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text
    }

    /// 换掉地址里的域名，照 mdurl.parse 找域名：在 // 之后、用户名的 @ 之后，到 / ? # 或端口为止；换不了时照原样
    private static func recodeHost(_ url: String, _ convert: (String) -> String?) -> String {
        let ns = url as NSString
        let scheme = protocolPattern.firstMatch(in: url)?.value
        if let scheme, !recodedProtocols.contains(scheme) { return url }
        let afterProtocol = scheme?.utf16.count ?? 0
        guard ns.length >= afterProtocol + 2, ns.substring(with: NSRange(location: afterProtocol, length: 2)) == "//" else { return url }
        let hostStart = afterProtocol + 2
        let hostEnd = firstIndex(of: ["/", "?", "#"], in: ns, from: hostStart) ?? ns.length
        let at = ns.range(of: "@", options: [.literal, .backwards], range: NSRange(location: hostStart, length: hostEnd - hostStart))
        let nameStart = at.location == NSNotFound ? hostStart : at.location + 1
        let colon = ns.range(of: ":", options: .literal, range: NSRange(location: nameStart, length: hostEnd - nameStart))
        let nameEnd = colon.location == NSNotFound ? hostEnd : colon.location
        guard nameEnd > nameStart, let converted = convert(ns.substring(with: NSRange(location: nameStart, length: nameEnd - nameStart))) else {
            return url
        }
        return ns.substring(to: nameStart) + converted + ns.substring(from: nameEnd)
    }

    private static func firstIndex(of characters: [String], in text: NSString, from start: Int) -> Int? {
        let set = CharacterSet(charactersIn: characters.joined())
        let found = text.rangeOfCharacter(from: set, options: [], range: NSRange(location: start, length: text.length - start))
        return found.location == NSNotFound ? nil : found.location
    }

    /// 照 mdurl.decode：一串 %XX 按 UTF-8 解开，解不开的换成替换字符，单字节的 [keepEscaped] 照原样
    private static func percentDecode(_ text: String) -> String {
        percentRun.replacing(in: text) { run in
            let bytes = stride(from: 0, to: run.value.utf16.count, by: 3).map { offset in
                Int((run.value as NSString).substring(with: NSRange(location: offset + 1, length: 2)), radix: 16)!
            }
            var result = ""
            var i = 0
            while i < bytes.count {
                let b1 = bytes[i]
                let take = b1 < 0x80 ? 1 : b1 & 0xE0 == 0xC0 ? 2 : b1 & 0xF0 == 0xE0 ? 3 : b1 & 0xF8 == 0xF0 ? 4 : 0
                if take == 1 {
                    if keepEscaped.contains(UInt16(b1)) {
                        result += String(format: "%%%02X", b1)
                    } else {
                        result.unicodeScalars.append(Unicode.Scalar(UInt8(b1)))
                    }
                    i += 1
                    continue
                }
                let tail = take > 1 && i + take <= bytes.count ? Array(bytes[(i + 1)..<(i + take)]) : nil
                guard let tail, tail.allSatisfy({ $0 & 0xC0 == 0x80 }) else {
                    result += "\u{FFFD}"
                    i += 1
                    continue
                }
                let code: Int
                let valid: Bool
                switch take {
                case 2:
                    code = (b1 << 6 & 0x7C0) | (tail[0] & 0x3F)
                    valid = code >= 0x80
                case 3:
                    code = (b1 << 12 & 0xF000) | (tail[0] << 6 & 0xFC0) | (tail[1] & 0x3F)
                    valid = code >= 0x800 && !(0xD800...0xDFFF).contains(code)
                default:
                    code = (b1 << 18 & 0x1C0000) | (tail[0] << 12 & 0x3F000) | (tail[1] << 6 & 0xFC0) | (tail[2] & 0x3F)
                    valid = (0x10000...0x10FFFF).contains(code)
                }
                if valid, let scalar = Unicode.Scalar(UInt32(code)) {
                    result.unicodeScalars.append(scalar)
                } else {
                    result += String(repeating: "\u{FFFD}", count: take)
                }
                i += take
            }
            return result
        }
    }

    /// 照 mdurl.encode：已经是 %XX 的照原样，字母、数字和 [urlSafe] 照原样，其余按 UTF-8 编成 %XX
    private static func percentEncode(_ text: String) -> String {
        let units = Array(text.utf16)
        var result = ""
        var i = 0
        func isHex(_ c: UInt16) -> Bool { (48...57).contains(c) || (65...70).contains(c) || (97...102).contains(c) }
        func isAlphanumeric(_ c: UInt16) -> Bool { (48...57).contains(c) || (65...90).contains(c) || (97...122).contains(c) }
        while i < units.count {
            let c = units[i]
            if c == UInt16(ascii: "%") && i + 2 < units.count && isHex(units[i + 1]) && isHex(units[i + 2]) {
                result += String(decoding: units[i..<(i + 3)], as: UTF16.self)
                i += 3
                continue
            }
            if c < 0x80 {
                result += isAlphanumeric(c) || urlSafe.contains(c) ? String(UnicodeScalar(UInt8(c))) : String(format: "%%%02X", c)
                i += 1
            } else if UTF16.isLeadSurrogate(c) && i + 1 < units.count && UTF16.isTrailSurrogate(units[i + 1]) {
                result += encodeComponent(String(decoding: units[i...(i + 1)], as: UTF16.self))
                i += 2
            } else if UTF16.isLeadSurrogate(c) || UTF16.isTrailSurrogate(c) {
                result += "%EF%BF%BD"
                i += 1
            } else {
                result += encodeComponent(String(decoding: [c], as: UTF16.self))
                i += 1
            }
        }
        return result
    }
}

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
