import Foundation

/* 给人看的时间和数字的写法。时间都按手机现在所在的时区算：app 开着时换了时区，日子和钟点也一致 */

/// 称呼一个人：知道名字时用名字，不知道时用 uid
public func nameOrUid(_ name: String?, _ uid: Int?) -> String {
    name ?? uid.map { "uid \($0)" } ?? ""
}

/// 这个时间在手机所在时区是哪一天（那天零点），按天分组用
public func localDay(_ time: Date) -> Date {
    Calendar.current.startOfDay(for: time)
}

/// 按天分组时一组的标题：今天、昨天、今年的写几月几日，更早的带上年份
public func dayTitle(_ day: Date, now: Date = .now) -> String {
    let calendar = Calendar.current
    if calendar.isDate(day, inSameDayAs: now) { return "今天" }
    if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(day, inSameDayAs: yesterday) { return "昨天" }
    let parts = calendar.dateComponents([.year, .month, .day], from: day)
    let month = parts.month ?? 0, date = parts.day ?? 0
    if parts.year == calendar.component(.year, from: now) { return "\(month)月\(date)日" }
    return "\(parts.year ?? 0)年\(month)月\(date)日"
}

/// 对话里隔一段时间写一次的时间：今天的只写几点几分，别的日子前面加上哪天
public func dayClockTime(_ time: Date, now: Date = .now) -> String {
    Calendar.current.isDate(time, inSameDayAs: now) ? clockTime(time) : "\(dayTitle(time, now: now)) \(clockTime(time))"
}

/// 几点几分，时和分都是两位数
public func clockTime(_ time: Date) -> String {
    let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
    return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
}

/// 相对时间，超过 30 天写日期
public func relativeTime(_ time: Date?, now: Date = .now) -> String {
    guard let time else { return "" }
    let seconds = Int(now.timeIntervalSince(time))
    switch seconds {
    case ..<60: return "刚刚"
    case ..<3600: return "\(seconds / 60) 分钟前"
    case ..<86_400: return "\(seconds / 3600) 小时前"
    case ..<(30 * 86_400): return "\(seconds / 86_400) 天前"
    default:
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: time)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// 计数，一万以上写成"x.x万"
public func compactCount(_ count: Int?) -> String {
    guard let count else { return "-" }
    return count < 10_000 ? "\(count)" : String(format: "%.1f万", Double(count) / 10_000)
}
