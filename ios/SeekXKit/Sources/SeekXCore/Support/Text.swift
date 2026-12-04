import Foundation

extension StringProtocol {
    /// 去掉两头的空白
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 去掉开头的空白
    var trimmedStart: String { String(drop(while: \.isWhitespace)) }

    /// 空的或者全是空白
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}

extension String {
    /// 空字符串时为 nil
    var nonEmpty: String? { isEmpty ? nil : self }

    /// 去掉末尾的换行
    var trimmingTrailingNewlines: String {
        var text = self
        while text.hasSuffix("\n") { text.removeLast() }
        return text
    }

    /// 前面最多 count 个 UTF-16 码元：站点按网页的 JavaScript 数字数，一个表情可能算两个
    func prefix(utf16 count: Int) -> String {
        guard count < utf16.count else { return self }
        var end = utf16.index(utf16.startIndex, offsetBy: max(count, 0))
        // 正好截在一个表情的两半中间时，这个表情不要
        if UTF16.isTrailSurrogate(utf16[end]) { end = utf16.index(before: end) }
        return String(utf16[..<end])!
    }

    /// 网页提交表单时的编码：字母、数字和 . - * _ 照原样，空格写成 +，其余按 UTF-8 写成 %XX
    var formURLEncoded: String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-*_")
        return (addingPercentEncoding(withAllowedCharacters: allowed) ?? self).replacingOccurrences(of: "%20", with: "+")
    }

    /// 解开表单编码：+ 是空格，%XX 按 UTF-8 解开；写法不对时为 nil
    var formURLDecoded: String? {
        replacingOccurrences(of: "+", with: " ").removingPercentEncoding
    }
}

extension UInt16 {
    /// ASCII 字符的码元，和 UInt8(ascii:) 一样
    init(ascii scalar: Unicode.Scalar) {
        self.init(scalar.value)
    }
}

extension Array {
    /// 下标越界时为 nil
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

extension Sequence {
    /// 按 key 去重，留第一个
    func uniqued<Key: Hashable>(by key: (Element) -> Key) -> [Element] {
        var seen = Set<Key>()
        return filter { seen.insert(key($0)).inserted }
    }
}
