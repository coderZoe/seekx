import Foundation

/// 解析用的文字，按 UTF-16 码元存：下标、长度和 commonmark-java 里 Java 字符串的一样
public typealias Chars = [UInt16]

extension UInt16 {
    /// ASCII 字符的码元，写在 switch 的 case 里用
    static func ascii(_ c: Unicode.Scalar) -> UInt16 { UInt16(c.value) }
}

extension String {
    /// 这段文字的 UTF-16 码元
    var chars: Chars { Array(utf16) }

    /// 由 UTF-16 码元组成的文字
    init<C: Collection>(chars: C) where C.Element == UInt16 {
        self.init(decoding: chars, as: UTF16.self)
    }

    /// 去掉两头的空格和控制字符（码元不大于空格的），commonmark-java 就是这样去的
    var trimmingSpacesAndControls: String {
        let units = chars
        var start = 0
        var end = units.count
        while start < end && units[start] <= .ascii(" ") { start += 1 }
        while end > start && units[end - 1] <= .ascii(" ") { end -= 1 }
        return start == 0 && end == units.count ? self : String(chars: units[start..<end])
    }
}

/// 一组 ASCII 字符，判断一个码元在不在里面
struct AsciiMatcher: Sendable {
    private var set = [Bool](repeating: false, count: 128)

    init(_ characters: String = "", ranges: [ClosedRange<Unicode.Scalar>] = []) {
        for scalar in characters.unicodeScalars { add(scalar) }
        for range in ranges {
            for value in range.lowerBound.value...range.upperBound.value { add(Unicode.Scalar(value)!) }
        }
    }

    private mutating func add(_ scalar: Unicode.Scalar) {
        precondition(scalar.isASCII, "只能放 ASCII 字符")
        set[Int(scalar.value)] = true
    }

    /// 再加上这些字符的一组
    func adding(_ characters: String = "", ranges: [ClosedRange<Unicode.Scalar>] = []) -> AsciiMatcher {
        var copy = self
        for scalar in characters.unicodeScalars { copy.add(scalar) }
        for range in ranges {
            for value in range.lowerBound.value...range.upperBound.value { copy.add(Unicode.Scalar(value)!) }
        }
        return copy
    }

    func matches(_ c: UInt16) -> Bool { c < 128 && set[Int(c)] }
}

/// 照 commonmark-java 的 Characters：在码元里找字符、跳过字符、判断字符的种类
enum Characters {
    static func find(_ c: UInt16, in s: Chars, from start: Int) -> Int? {
        var i = start
        while i < s.count {
            if s[i] == c { return i }
            i += 1
        }
        return nil
    }

    static func findLineBreak(in s: Chars, from start: Int) -> Int? {
        var i = start
        while i < s.count {
            if s[i] == .ascii("\n") || s[i] == .ascii("\r") { return i }
            i += 1
        }
        return nil
    }

    static func isBlank(_ s: Chars) -> Bool { skipSpaceTab(s, from: 0, to: s.count) == s.count }

    static func hasNonSpace(_ s: Chars) -> Bool { skip(.ascii(" "), s, from: 0, to: s.count) != s.count }

    /// index 处的字（代理对算一个）是不是字母
    static func isLetter(_ s: Chars, at index: Int) -> Bool {
        guard let scalar = codePoint(s, at: index) else { return false }
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: return true
        default: return false
        }
    }

    static func isSpaceOrTab(_ s: Chars, at index: Int) -> Bool {
        index < s.count && (s[index] == .ascii(" ") || s[index] == .ascii("\t"))
    }

    /// Unicode 的标点和符号（P、S 两类），再加上几个 ASCII 符号
    static func isPunctuation(_ codePoint: Int) -> Bool {
        if let scalar = Unicode.Scalar(UInt32(clamping: codePoint)) {
            switch scalar.properties.generalCategory {
            case .dashPunctuation, .openPunctuation, .closePunctuation, .connectorPunctuation, .otherPunctuation,
                 .initialPunctuation, .finalPunctuation, .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol:
                return true
            default: break
            }
        }
        switch codePoint {
        case 0x24, 0x2B, 0x3C, 0x3D, 0x3E, 0x5E, 0x60, 0x7C, 0x7E: return true  // $ + < = > ^ ` | ~
        default: return false
        }
    }

    static func isWhitespace(_ codePoint: Int) -> Bool {
        switch codePoint {
        case 0x20, 0x09, 0x0A, 0x0C, 0x0D: return true
        default:
            guard let scalar = Unicode.Scalar(UInt32(clamping: codePoint)) else { return false }
            return scalar.properties.generalCategory == .spaceSeparator
        }
    }

    static func skip(_ c: UInt16, _ s: Chars, from start: Int, to end: Int) -> Int {
        var i = start
        while i < end {
            if s[i] != c { return i }
            i += 1
        }
        return end
    }

    /// 从 start 往回跳过 c，到 last 为止；全是 c 时是 last - 1
    static func skipBackwards(_ c: UInt16, _ s: Chars, from start: Int, to last: Int) -> Int {
        var i = start
        while i >= last {
            if s[i] != c { return i }
            i -= 1
        }
        return last - 1
    }

    static func skipSpaceTab(_ s: Chars, from start: Int, to end: Int) -> Int {
        var i = start
        while i < end {
            if s[i] != .ascii(" ") && s[i] != .ascii("\t") { return i }
            i += 1
        }
        return end
    }

    /// 从 start 往回跳过空格和制表符，到 last 为止；全是时是 last - 1
    static func skipSpaceTabBackwards(_ s: Chars, from start: Int, to last: Int) -> Int {
        var i = start
        while i >= last {
            if s[i] != .ascii(" ") && s[i] != .ascii("\t") { return i }
            i -= 1
        }
        return last - 1
    }

    /// index 处的字，高低代理连着时合成一个
    static func codePoint(_ s: Chars, at index: Int) -> Unicode.Scalar? {
        let c = s[index]
        if UTF16.isLeadSurrogate(c), index + 1 < s.count, UTF16.isTrailSurrogate(s[index + 1]) {
            return Unicode.Scalar(UTF16.decode(UTF16.EncodedScalar([c, s[index + 1]])).value)
        }
        return Unicode.Scalar(UInt32(c))
    }
}

/// 正则，位置按 UTF-16 码元数，和这里的 Chars 一样；底下是系统的 NSRegularExpression，写法和 commonmark-java 用的 Java 正则一样
struct UTF16Regex: @unchecked Sendable {
    private let regex: NSRegularExpression
    private let whole: NSRegularExpression

    init(_ pattern: String, caseInsensitive: Bool = false) {
        let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        regex = try! NSRegularExpression(pattern: pattern, options: options)
        whole = try! NSRegularExpression(pattern: "\\A(?:\(pattern))\\z", options: options)
    }

    /// 文字里有没有能对上的一段
    func find(in s: String) -> Bool { firstMatch(in: s) != nil }

    /// 整段文字都对得上
    func matches(_ s: String) -> Bool {
        whole.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil
    }

    func firstMatch(in s: String) -> NSTextCheckingResult? {
        regex.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length))
    }

    func matches(in s: String) -> [NSTextCheckingResult] {
        regex.matches(in: s, range: NSRange(location: 0, length: (s as NSString).length))
    }
}
