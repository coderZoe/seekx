/// 把带终端控制符的文字解析成带样式的文字段：文字颜色、背景色、加粗、斜体、下划线
enum AnsiParser {
    private static let escape: UInt16 = 0x1B
    private static let standard = [
        0x2E3436, 0xCC4B4B, 0x4E9A06, 0xC4A000, 0x4A86C8, 0xAD6FA8, 0x06989A, 0xD3D7CF,
        0x777A75, 0xEF6464, 0x8AE234, 0xFCE94F, 0x729FCF, 0xCF9FCA, 0x34E2E2, 0xEEEEEC,
    ]

    /// 颜色编号和红绿蓝每一份的范围
    private static let colorRange = 0...255

    private struct Style {
        var rgb: Int?
        var background: Int?
        var bold = false
        var italic = false
        var underline = false
    }

    static func parse(_ text: String) -> [CodeRun] {
        let units = Array(text.utf16)
        var runs: [CodeRun] = []
        var current: [UInt16] = []
        var style = Style()
        var index = 0

        func flush() {
            if !current.isEmpty {
                runs.append(CodeRun(text: String(decoding: current, as: UTF16.self), rgb: style.rgb, background: style.background,
                                    bold: style.bold, italic: style.italic, underline: style.underline))
            }
            current.removeAll()
        }

        while index < units.count {
            let char = units[index]
            if char == escape {
                let end = sequenceEnd(units, index)
                if units[safe: index + 1] == UInt16(ascii: "[") && units[safe: end - 1] == UInt16(ascii: "m") {
                    flush()
                    style = applySgr(String(decoding: units[(index + 2)..<(end - 1)], as: UTF16.self), style)
                }
                index = end
            } else if char == UInt16(ascii: "\r") {
                if units[safe: index + 1] != UInt16(ascii: "\n") { current.append(UInt16(ascii: "\n")) }
                index += 1
            } else {
                current.append(char)
                index += 1
            }
        }
        flush()
        return runs
    }

    private static func sequenceEnd(_ units: [UInt16], _ start: Int) -> Int {
        if units[safe: start + 1] != UInt16(ascii: "[") { return min(start + 2, units.count) }
        var index = start + 2
        while index < units.count && !(UInt16(ascii: "@")...UInt16(ascii: "~")).contains(units[index]) { index += 1 }
        return min(index + 1, units.count)
    }

    private static func applySgr(_ params: String, _ start: Style) -> Style {
        let codes = params.split(separator: ";", omittingEmptySubsequences: false).map { Int($0) ?? 0 }
        var style = start
        var index = 0
        while index < codes.count {
            let code = codes[index]
            switch code {
            case 0: style = Style()
            case 1: style.bold = true
            case 3: style.italic = true
            case 4: style.underline = true
            case 22: style.bold = false
            case 23: style.italic = false
            case 24: style.underline = false
            case 39: style.rgb = nil
            case 49: style.background = nil
            case 30...37: style.rgb = standard[code - 30]
            case 90...97: style.rgb = standard[code - 90 + 8]
            case 40...47: style.background = standard[code - 40]
            case 100...107: style.background = standard[code - 100 + 8]
            case 38, 48:
                let (color, used) = extendedColor(codes, index + 1)
                if code == 38 { style.rgb = color } else { style.background = color }
                index += used
            default: break
            }
            index += 1
        }
        return style
    }

    /// 读取 5;n 和 2;r;g;b 两种扩展颜色，返回颜色（编号不在 0 到 255 里的不是颜色，为 nil）和用掉的参数个数
    private static func extendedColor(_ codes: [Int], _ start: Int) -> (Int?, Int) {
        switch codes[safe: start] {
        case 5: return (codes[safe: start + 1].flatMap { colorRange.contains($0) ? palette256($0) : nil }, 2)
        case 2:
            let rgb = (0..<3).map { codes[safe: start + 1 + $0] ?? 0 }
            return (rgb.allSatisfy(colorRange.contains) ? (rgb[0] << 16) | (rgb[1] << 8) | rgb[2] : nil, 4)
        default: return (nil, 0)
        }
    }

    private static func palette256(_ code: Int) -> Int {
        switch code {
        case 0...15: return standard[code]
        case 16...231:
            let value = code - 16
            func level(_ step: Int) -> Int { step == 0 ? 0 : 55 + step * 40 }
            return (level(value / 36) << 16) | (level(value / 6 % 6) << 8) | level(value % 6)
        default:
            let gray = 8 + (code - 232) * 10
            return (gray << 16) | (gray << 8) | gray
        }
    }
}
