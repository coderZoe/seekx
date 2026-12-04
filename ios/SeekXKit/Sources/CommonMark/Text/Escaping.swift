import Foundation

/// 照 commonmark-java 的 Escaping：反斜杠转义、实体字符、网页转义、链接标签的比较写法
enum Escaping {
    static let escapable = "[!\"#$%&'()*+,./:;<=>?@\\[\\\\\\]^_`{|}~-]"
    static let entity = "&(?:#x[a-f0-9]{1,6}|#[0-9]{1,7}|[a-z][a-z0-9]{1,31});"

    private static let backslashOrAmp = UTF16Regex("[\\\\&]")
    private static let entityOrEscapedChar = UTF16Regex("\\\\" + escapable + "|" + entity, caseInsensitive: true)
    private static let whitespace = UTF16Regex("[ \\t\\r\\n]+")

    /// 网页里要转义的四个字符
    static func escapeHtml(_ input: String) -> String {
        guard input.contains(where: { $0 == "&" || $0 == "<" || $0 == ">" || $0 == "\"" }) else { return input }
        var result = ""
        result.reserveCapacity(input.utf8.count + 16)
        for scalar in input.unicodeScalars {
            switch scalar {
            case "&": result += "&amp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\"": result += "&quot;"
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    /// 解开反斜杠转义和实体字符
    static func unescapeString(_ s: String) -> String {
        guard backslashOrAmp.find(in: s) else { return s }
        let ns = s as NSString
        let matches = entityOrEscapedChar.matches(in: s)
        guard !matches.isEmpty else { return s }
        var result = ""
        var lastEnd = 0
        for match in matches {
            result += ns.substring(with: NSRange(location: lastEnd, length: match.range.location - lastEnd))
            let found = ns.substring(with: match.range)
            if found.hasPrefix("\\") {
                result += String(found.dropFirst())
            } else {
                result += Html5Entities.entityToString(found)
            }
            lastEnd = match.range.location + match.range.length
        }
        if lastEnd != ns.length {
            result += ns.substring(from: lastEnd)
        }
        return result
    }

    /// 链接标签比较时的写法：去掉两头空白，大小写统一，连着的空白合成一个空格
    static func normalizeLabelContent(_ input: String) -> String {
        let caseFolded = input.trimmingSpacesAndControls.lowercased().uppercased()
        let ns = caseFolded as NSString
        let matches = whitespace.matches(in: caseFolded)
        guard !matches.isEmpty else { return caseFolded }
        var result = ""
        var lastEnd = 0
        for match in matches {
            result += ns.substring(with: NSRange(location: lastEnd, length: match.range.location - lastEnd)) + " "
            lastEnd = match.range.location + match.range.length
        }
        result += ns.substring(from: lastEnd)
        return result
    }
}

/// 网页的实体字符：&名字; 和 &#数字;
enum Html5Entities {
    private static let named: [String: String] = {
        var entities: [String: String] = [:]
        guard let url = Bundle.module.url(forResource: "entities", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            preconditionFailure("读不到网页实体字符表")
        }
        // 有的值是单独一个组合符号，和等号算成一个字，所以按 Unicode 标量找等号
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let scalars = line.unicodeScalars
            guard let equal = scalars.firstIndex(of: "=") else { continue }
            let key = String(String.UnicodeScalarView(scalars[..<equal]))
            entities[key] = String(String.UnicodeScalarView(scalars[scalars.index(after: equal)...]))
        }
        entities["NewLine"] = "\n"
        return entities
    }()

    static func entityToString(_ input: String) -> String {
        guard input.hasPrefix("&"), input.hasSuffix(";") else { return input }
        var value = Substring(input.dropFirst().dropLast())
        if value.hasPrefix("#") {
            value = value.dropFirst()
            var radix = 10
            if value.hasPrefix("x") || value.hasPrefix("X") {
                value = value.dropFirst()
                radix = 16
            }
            guard let code = Int(value, radix: radix), code != 0,
                  let scalar = Unicode.Scalar(UInt32(clamping: code)) else { return "\u{FFFD}" }
            return String(scalar)
        }
        return named[String(value)] ?? input
    }
}
