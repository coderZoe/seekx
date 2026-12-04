import Foundation

/// 国际化域名和它的 ASCII 写法（xn-- 开头）互换，照 RFC 3492 的 Punycode 和 IDNA 的规则：
/// 每一段先规范成小写和标准形式再编码；句号也认中文的"。"和全角的"．"
enum Punycode {
    private static let base = 36
    private static let tMin = 1
    private static let tMax = 26
    private static let skew = 38
    private static let damp = 700
    private static let initialBias = 72
    private static let initialN = 0x80
    private static let prefix = "xn--"
    private static let maxLabelLength = 63

    /// 换成 ASCII 写法，写法不对（某一段太长、是空的）时为 nil
    static func toASCII(_ host: String) -> String? {
        let labels = labels(of: host)
        var result: [String] = []
        for label in labels {
            let normalized = label.precomposedStringWithCompatibilityMapping.lowercased()
            let ascii = normalized.unicodeScalars.allSatisfy(\.isASCII) ? normalized : encode(normalized).map { prefix + $0 }
            guard let ascii, !ascii.isEmpty || label == labels.last, ascii.utf8.count <= maxLabelLength else { return nil }
            result.append(ascii)
        }
        return result.joined(separator: ".")
    }

    /// xn-- 开头的段换回原来的字，解不开的照原样
    static func toUnicode(_ host: String) -> String {
        labels(of: host).map { label in
            guard label.lowercased().hasPrefix(prefix), let decoded = decode(String(label.dropFirst(prefix.count)).lowercased()) else { return label }
            return decoded
        }.joined(separator: ".")
    }

    private static func labels(of host: String) -> [String] {
        host.split(omittingEmptySubsequences: false) { ".。．｡".contains($0) }.map(String.init)
    }

    private static func adapt(_ delta: Int, _ numPoints: Int, _ firstTime: Bool) -> Int {
        var delta = firstTime ? delta / damp : delta / 2
        delta += delta / numPoints
        var k = 0
        while delta > ((base - tMin) * tMax) / 2 {
            delta /= base - tMin
            k += base
        }
        return k + (base - tMin + 1) * delta / (delta + skew)
    }

    private static func digit(_ value: Int) -> Character {
        Character(Unicode.Scalar(UInt8(value < 26 ? value + 97 : value + 22)))
    }

    private static func encode(_ input: String) -> String? {
        let scalars = input.unicodeScalars.map { Int($0.value) }
        var output = String(String.UnicodeScalarView(input.unicodeScalars.filter(\.isASCII)))
        let basicCount = output.count
        var handled = basicCount
        if basicCount > 0 { output.append("-") }
        var n = initialN
        var delta = 0
        var bias = initialBias
        while handled < scalars.count {
            guard let m = scalars.filter({ $0 >= n }).min() else { return nil }
            delta += (m - n) * (handled + 1)
            n = m
            for c in scalars {
                if c < n { delta += 1 }
                if c == n {
                    var q = delta
                    var k = base
                    while true {
                        let t = k <= bias ? tMin : k >= bias + tMax ? tMax : k - bias
                        if q < t { break }
                        output.append(digit(t + (q - t) % (base - t)))
                        q = (q - t) / (base - t)
                        k += base
                    }
                    output.append(digit(q))
                    bias = adapt(delta, handled + 1, handled == basicCount)
                    delta = 0
                    handled += 1
                }
            }
            delta += 1
            n += 1
        }
        return output
    }

    private static func decode(_ input: String) -> String? {
        var output: [Int] = []
        let chars = Array(input.unicodeScalars)
        var position = 0
        if let dash = chars.lastIndex(of: "-") {
            output = chars[..<dash].map { Int($0.value) }
            guard output.allSatisfy({ $0 < 0x80 }) else { return nil }
            position = dash + 1
        }
        var n = initialN
        var i = 0
        var bias = initialBias
        while position < chars.count {
            let oldI = i
            var w = 1
            var k = base
            while true {
                guard position < chars.count else { return nil }
                let value = chars[position].value
                position += 1
                let d: Int
                switch value {
                case 48...57: d = Int(value) - 22
                case 65...90: d = Int(value) - 65
                case 97...122: d = Int(value) - 97
                default: return nil
                }
                i += d * w
                let t = k <= bias ? tMin : k >= bias + tMax ? tMax : k - bias
                if d < t { break }
                w *= base - t
                k += base
            }
            bias = adapt(i - oldI, output.count + 1, oldI == 0)
            n += i / (output.count + 1)
            i %= output.count + 1
            output.insert(n, at: i)
            i += 1
        }
        var result = String.UnicodeScalarView()
        for code in output {
            guard let scalar = Unicode.Scalar(UInt32(code)) else { return nil }
            result.append(scalar)
        }
        return String(result)
    }
}
