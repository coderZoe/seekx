import Foundation

/// 正则，位置按 UTF-16 码元数：站点的规则来自网页的 JavaScript，它就是这样数的（Swift 自带的 Regex 按字数，一个表情算一个）。
/// 底下是系统的 NSRegularExpression；从某处开始找时，^ 仍只认整段的开头，前后的判断也看得到这一处之前的字，和网页一样
struct UTF16Regex: @unchecked Sendable {
    private let regex: NSRegularExpression
    private let whole: NSRegularExpression

    init(_ pattern: String, ignoreCase: Bool = false) {
        let options: NSRegularExpression.Options = ignoreCase ? [.caseInsensitive] : []
        regex = try! NSRegularExpression(pattern: pattern, options: options)
        whole = try! NSRegularExpression(pattern: "\\A(?:\(pattern))\\z", options: options)
    }

    /// 一处匹配，位置都是 UTF-16 码元的下标
    struct Match {
        fileprivate let result: NSTextCheckingResult
        fileprivate let text: NSString

        var start: Int { result.range.location }
        var end: Int { result.range.location + result.range.length }
        var value: String { text.substring(with: result.range) }
        /// 整段文字里这一处后面的部分
        var textAfter: String { text.substring(from: end) }

        /// 第 index 组的文字，这一组没参与匹配时为 nil
        func group(_ index: Int) -> String? {
            let range = result.range(at: index)
            return range.location == NSNotFound ? nil : text.substring(with: range)
        }
    }

    /// 从 from 开始找第一处
    func firstMatch(in text: String, from: Int = 0) -> Match? {
        let ns = text as NSString
        guard from <= ns.length else { return nil }
        let range = NSRange(location: from, length: ns.length - from)
        return regex.firstMatch(in: text, options: [.withTransparentBounds, .withoutAnchoringBounds], range: range)
            .map { Match(result: $0, text: ns) }
    }

    func matches(in text: String) -> [Match] {
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { Match(result: $0, text: ns) }
    }

    /// 整段都对得上时的匹配
    func wholeMatch(in text: String) -> Match? {
        let ns = text as NSString
        return whole.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)).map { Match(result: $0, text: ns) }
    }

    func contains(in text: String) -> Bool { firstMatch(in: text) != nil }

    /// 从 at 那里就对得上的匹配
    func prefixMatch(in text: String, at start: Int) -> Match? {
        let ns = text as NSString
        guard start <= ns.length else { return nil }
        let range = NSRange(location: start, length: ns.length - start)
        return regex.firstMatch(in: text, options: [.anchored, .withTransparentBounds, .withoutAnchoringBounds], range: range)
            .map { Match(result: $0, text: ns) }
    }

    /// 每一处换成 transform 给的文字
    func replacing(in text: String, _ transform: (Match) -> String) -> String {
        let ns = text as NSString
        var result = ""
        var last = 0
        for match in matches(in: text) {
            result += ns.substring(with: NSRange(location: last, length: match.start - last)) + transform(match)
            last = match.end
        }
        return result + ns.substring(from: last)
    }

    func replacing(in text: String, with replacement: String) -> String {
        replacing(in: text) { _ in replacement }
    }
}
