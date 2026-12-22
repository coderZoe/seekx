import Foundation
import SeekXUI

/// 同一天的一组：date 是那天零点，这一组都没有时间时为 nil；offset 是这一组第一条在整个列表里是第几条
struct Day<Item> {
    let date: Date?
    let offset: Int
    let items: [Item]
}

/// 按手机所在时区的日子分组，没有时间的跟着前一条。一天只有一组：手机的时间往回调过时，同一天的记录不一定挨着
func groupByDay<Item>(_ items: [Item], time: (Item) -> Date?) -> [Day<Item>] {
    var dates: [Date?] = []
    var groups: [Date?: [Item]] = [:]
    var date: Date?
    for item in items {
        date = time(item).map(localDay) ?? date
        if groups[date] == nil { dates.append(date) }
        groups[date, default: []].append(item)
    }
    var offset = 0
    return dates.map { date in
        let items = groups[date] ?? []
        defer { offset += items.count }
        return Day(date: date, offset: offset, items: items)
    }
}
