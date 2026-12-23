import Foundation

/// 读出 JSON 对象最外层每个键对应的值的原文，原样转交时用（键的顺序、数字的写法都不变）
enum RawJSON {
    static func topLevelValues(_ text: String) -> [String: String] {
        let bytes = Array(text.utf8)
        var index = 0
        var result: [String: String] = [:]

        func skipSpace() {
            while index < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[index]) { index += 1 }
        }

        /// 跳过一个字符串，index 停在结束的引号后面
        func skipString() -> Bool {
            guard index < bytes.count, bytes[index] == UInt8(ascii: "\"") else { return false }
            index += 1
            while index < bytes.count {
                switch bytes[index] {
                case UInt8(ascii: "\\"): index += 2
                case UInt8(ascii: "\""):
                    index += 1
                    return true
                default: index += 1
                }
            }
            return false
        }

        /// 跳过一个值，套着的对象和数组整个跳过
        func skipValue() -> Bool {
            skipSpace()
            guard index < bytes.count else { return false }
            if bytes[index] == UInt8(ascii: "\"") { return skipString() }
            if bytes[index] == UInt8(ascii: "{") || bytes[index] == UInt8(ascii: "[") {
                var depth = 0
                while index < bytes.count {
                    switch bytes[index] {
                    case UInt8(ascii: "\""):
                        if !skipString() { return false }
                        continue
                    case UInt8(ascii: "{"), UInt8(ascii: "["): depth += 1
                    case UInt8(ascii: "}"), UInt8(ascii: "]"):
                        depth -= 1
                        if depth == 0 {
                            index += 1
                            return true
                        }
                    default: break
                    }
                    index += 1
                }
                return false
            }
            while index < bytes.count, ![UInt8(ascii: ","), UInt8(ascii: "}"), UInt8(ascii: "]")].contains(bytes[index]) { index += 1 }
            return true
        }

        skipSpace()
        guard index < bytes.count, bytes[index] == UInt8(ascii: "{") else { return [:] }
        index += 1
        while true {
            skipSpace()
            let keyStart = index
            guard skipString() else { return result }
            let keyText = String(decoding: bytes[keyStart..<index], as: UTF8.self)
            guard let key = (try? JSONSerialization.jsonObject(with: Data(keyText.utf8), options: .fragmentsAllowed)) as? String else { return result }
            skipSpace()
            guard index < bytes.count, bytes[index] == UInt8(ascii: ":") else { return result }
            index += 1
            skipSpace()
            let valueStart = index
            guard skipValue() else { return result }
            result[key] = String(decoding: bytes[valueStart..<index], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            skipSpace()
            guard index < bytes.count, bytes[index] == UInt8(ascii: ",") else { return result }
            index += 1
        }
    }
}
