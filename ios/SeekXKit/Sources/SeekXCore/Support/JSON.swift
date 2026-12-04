import Foundation

/// 站点接口给的 JSON 对象。站点有的数字写成字符串、有的真假写成 "true"，取整数和真假时两种写法都认；取字符串只认字符串
struct JSONObject {
    let values: [String: Any]

    init(_ values: [String: Any]) {
        self.values = values
    }

    /// 解析 JSON 对象，内容不是对象时为 nil
    init?(text: String) {
        guard let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { return nil }
        values = object
    }

    func object(_ key: String) -> JSONObject? {
        (values[key] as? [String: Any]).map(JSONObject.init)
    }

    func array(_ key: String) -> [Any]? { values[key] as? [Any] }

    /// 数组里的对象，没有这个键或不是数组时为空
    func objects(_ key: String) -> [JSONObject] {
        (array(key) ?? []).compactMap { ($0 as? [String: Any]).map(JSONObject.init) }
    }

    func string(_ key: String) -> String? { values[key] as? String }

    func int(_ key: String) -> Int? { JSONValue.int(values[key]) }

    func bool(_ key: String) -> Bool? { JSONValue.bool(values[key]) }

    /// 值当成真假，和网页脚本直接拿它来判断一样：没有、null、false、0、空字符串是假，其余是真
    func truthy(_ key: String) -> Bool {
        switch values[key] {
        case nil, is NSNull: return false
        case let text as String: return !text.isEmpty
        case let number as NSNumber:
            if JSONValue.isBool(number) { return number.boolValue }
            return number.doubleValue != 0 && !number.doubleValue.isNaN
        default: return true
        }
    }

    /// 站点按 ISO 8601 写的时间，没有或读不懂时为 nil
    func date(_ key: String) -> Date? { string(key).flatMap(parseSiteDate) }

    /// 接口里的开关值是 0 和 1
    func flag(_ key: String) -> Bool { (int(key) ?? 0) != 0 }

    /// 数字、字符串、真假写成文字，null、对象和数组为 nil
    func text(_ key: String) -> String? { JSONValue.text(values[key]) }
}

/// JSON 里单个值的取法，规则见 [JSONObject]
enum JSONValue {
    static func isBool(_ number: NSNumber) -> Bool {
        CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    /// 整数：JSON 里的整数（不是小数），或者内容是整数的字符串
    static func int(_ value: Any?) -> Int? {
        if let text = value as? String { return Int(text) }
        guard let number = value as? NSNumber, !isBool(number), !CFNumberIsFloatType(number) else { return nil }
        return number.intValue
    }

    static func bool(_ value: Any?) -> Bool? {
        switch value {
        case let text as String: return text == "true" ? true : text == "false" ? false : nil
        case let number as NSNumber where isBool(number): return number.boolValue
        default: return nil
        }
    }

    static func text(_ value: Any?) -> String? {
        switch value {
        case let text as String: return text
        case let number as NSNumber: return isBool(number) ? String(number.boolValue) : number.stringValue
        default: return nil
        }
    }
}

/// 写请求内容：键按给的顺序排，和站点网页发出的一样；值可以是字符串、整数、真假、nil、数组和嵌套的键值对
enum JSONWriter {
    static func object(_ fields: KeyValuePairs<String, Any?>) -> String {
        "{" + fields.map { key, value in string(key) + ":" + encode(value) }.joined(separator: ",") + "}"
    }

    private static func encode(_ value: Any?) -> String {
        switch value {
        case nil, is NSNull: "null"
        case let text as String: string(text)
        case let flag as Bool: flag ? "true" : "false"
        case let number as Int: String(number)
        case let list as [Any?]: "[" + list.map(encode).joined(separator: ",") + "]"
        case let fields as KeyValuePairs<String, Any?>: object(fields)
        default: preconditionFailure("写不成 JSON 的值：\(String(describing: value))")
        }
    }

    /// JSON 字符串：引号、反斜杠和控制字符转义，别的照原样
    static func string(_ text: String) -> String {
        var result = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": result += "\\\""
            case "\\": result += "\\\\"
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            case "\u{08}": result += "\\b"
            case "\u{0C}": result += "\\f"
            case _ where scalar.value < 0x20: result += String(format: "\\u%04x", scalar.value)
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result + "\""
    }
}

/// 站点按 ISO 8601 写的时间（可带毫秒），读不懂时为 nil
func parseSiteDate(_ text: String) -> Date? {
    try? Date(text, strategy: text.contains(".") ? withFraction : plain)
}

private let withFraction = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
private let plain = Date.ISO8601FormatStyle()
