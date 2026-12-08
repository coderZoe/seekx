import Foundation
import SeekXUI

/// 同一天的一组：date 是那天零点，这一组都没有时间时为 nil；offset 是这一组第一条在整个列表里是第几条
struct Day<Item> {
    let date: Date?
    let offset: Int
    let items: [Item]
}

/// 按手机所在时区的日子把挨着的分到一组，没有时间的跟着前一条。列表要已经按时间排好
func groupByDay<Item>(_ items: [Item], time: (Item) -> Date?) -> [Day<Item>] {
    var days: [Day<Item>] = []
    var date: Date?
    var offset = 0
    var current: [Item] = []
    for (index, item) in items.enumerated() {
        let day = time(item).map(localDay) ?? date
        if !current.isEmpty, day != date {
            days.append(Day(date: date, offset: offset, items: current))
            offset = index
            current = []
        }
        date = day
        current.append(item)
    }
    if !current.isEmpty { days.append(Day(date: date, offset: offset, items: current)) }
    return days
}
