import Foundation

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

    /// 链接显示的字：域名里的 xn-- 换回原来的字，%XX 解成字（`keepEscaped` 不解）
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

    /// 照 mdurl.decode：一串 %XX 按 UTF-8 解开，解不开的换成替换字符，单字节的 `keepEscaped` 照原样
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

    /// 照 mdurl.encode：已经是 %XX 的照原样，字母、数字和 `urlSafe` 照原样，其余按 UTF-8 编成 %XX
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
