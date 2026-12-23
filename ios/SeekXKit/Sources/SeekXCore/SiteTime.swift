import Foundation

/// 网页在中文环境下写时间的样子（浏览器的 toLocaleString），引用里的发布时间、管理记录的时间都照它
enum SiteTime {
    static func text(_ time: Date, zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: time)
        return String(format: "%d/%d/%d %02d:%02d:%02d", parts.year!, parts.month!, parts.day!, parts.hour!, parts.minute!, parts.second!)
    }
}
