import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let recordIcon: CGFloat = 36
private let recordGlyph: CGFloat = 19
private let recordPadding: CGFloat = 16
private let recordIconGap: CGFloat = 12

/// 同一天两条记录之间的细线从标题开头画起
private let recordDividerStart = recordPadding + recordIcon + recordIconGap

/// 第一页还没到时画几行占位
private let boneRows = 6

/// 我的鸡腿记录：每条前面是鸡腿图标，标题是站点写的原因，原样显示
public struct CoinRecordsScreen: View {
    private let forum: Forum
    @ObservedObject private var wallet: Wallet
    private let onBack: () -> Void
    @StateObject private var list: PagedList<CoinRecord, Int>

    public init(forum: Forum, onBack: @escaping () -> Void) {
        self.forum = forum
        wallet = forum.wallet
        self.onBack = onBack
        _list = StateObject(wrappedValue: PagedList(id: \.self, errorText: { $0.userMessage }) { [wallet = forum.wallet] page in
            let records = try await wallet.coins(page)
            return (records.items, records.next)
        })
    }

    public var body: some View {
        LedgerPage(title: "鸡腿记录", amount: wallet.balance?.coin, unit: "个鸡腿", list: list, time: \.time, change: \.change, onBack: onBack) { record in
            RecordRow(title: record.reason, time: record.time, change: record.change, balance: record.balance) {
                RecordBadge(icon: Image(icon: .chicken), accent: Theme.amberAccent)
            }
        }
    }
}

/// 我的星辰记录：有对方时前面是对方的头像，点了打开这个人，没有对方时是星辰图标
public struct StardustRecordsScreen: View {
    private let forum: Forum
    @ObservedObject private var wallet: Wallet
    private let onBack: () -> Void
    private let onOpenUser: OpenUser
    @StateObject private var list: PagedList<StardustRecord, Int>

    public init(forum: Forum, onBack: @escaping () -> Void, onOpenUser: @escaping OpenUser) {
        self.forum = forum
        wallet = forum.wallet
        self.onBack = onBack
        self.onOpenUser = onOpenUser
        _list = StateObject(wrappedValue: PagedList(id: \.id, errorText: { $0.userMessage }) { [wallet = forum.wallet] before in
            let records = try await wallet.stardust(before)
            return (records.items, records.next)
        })
    }

    public var body: some View {
        LedgerPage(title: "星辰记录", amount: wallet.balance?.stardust, unit: "个星辰", list: list, time: \.time, change: \.change, onBack: onBack) { record in
            RecordRow(title: stardustTitle(record), time: record.time, change: record.change, balance: record.balance) {
                if let peer = record.peer {
                    UserButton(uid: peer, name: nil, open: onOpenUser) {
                        Avatar(uid: peer, size: recordIcon)
                    }
                } else {
                    RecordBadge(icon: Image(icon: .stardust), accent: Theme.primary)
                }
            }
        }
    }

    private func stardustTitle(_ record: StardustRecord) -> String {
        guard record.kind == .transfer, let peer = record.peer else { return record.typeName }
        return record.change < 0 ? "转账给 uid \(peer)" : "收到 uid \(peer) 的转账"
    }
}

/// 鸡腿和星辰记录共用的页：最上面写现在的数和今天的增减，下面按天分组列出记录
private struct LedgerPage<Record, Key, Row: View>: View {
    let title: String
    let amount: Int?
    let unit: String
    @ObservedObject var list: PagedList<Record, Key>
    let time: (Record) -> Date?
    let change: (Record) -> Int
    let onBack: () -> Void
    let row: (Record) -> Row
    @State private var scrolled = false

    init(
        title: String,
        amount: Int?,
        unit: String,
        list: PagedList<Record, Key>,
        time: @escaping (Record) -> Date?,
        change: @escaping (Record) -> Int,
        onBack: @escaping () -> Void,
        @ViewBuilder row: @escaping (Record) -> Row
    ) {
        self.title = title
        self.amount = amount
        self.unit = unit
        self.list = list
        self.time = time
        self.change = change
        self.onBack = onBack
        self.row = row
    }

    var body: some View {
        let days = groupByDay(list.items, time: time)
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text(title).textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: list.refresh) { _ in
                LazyVStack(spacing: 0) {
                    Summary(amount: amount, unit: unit, today: todayChange(days))
                    Records(list: list, days: days, row: row)
                }
                .padding(.top, 2)
                .padding(.bottom, 16)
            }
        }
        .background(Theme.groupedBackground)
    }

    /// 今天的增减：今天的记录还没取全时为 nil，今天没有记录时也是 nil
    private func todayChange(_ days: [Day<Record>]) -> Int? {
        let today = localDay(.now)
        let complete = list.ended || days.contains { $0.date.map { $0 < today } ?? false }
        guard complete else { return nil }
        return days.first { $0.date == today }?.items.reduce(0) { $0 + change($1) }
    }
}

/// 汇总卡下面的内容：第一页没到时是占位，没有内容时是提示，有内容时按天一张卡，最后是加载中、出错或到底了
private struct Records<Record, Key, Row: View>: View {
    @ObservedObject var list: PagedList<Record, Key>
    let days: [Day<Record>]
    let row: (Record) -> Row

    var body: some View {
        if list.waitingFirst {
            Skeleton {
                GroupCard {
                    ForEach(0..<boneRows, id: \.self) { _ in RecordBone() }
                }
                .padding(.top, 22)
            }
            .loadsMoreWhenShown(list)
        } else if list.items.isEmpty {
            Group {
                if let error = list.error {
                    ListNote(error, action: "重试", perform: list.loadMore)
                } else {
                    ListNote("还没有记录")
                }
            }
            .padding(.top, 32)
        } else {
            ForEach(days, id: \.offset) { day in
                GroupTitle(day.date.map { dayTitle($0) } ?? "")
                ForEach(Array(day.items.enumerated()), id: \.offset) { index, record in
                    GroupRow(first: index == 0, last: index == day.items.count - 1, dividerStart: recordDividerStart) {
                        row(record)
                    }
                    .loadsMore(list, at: day.offset + index, of: list.items.count)
                }
            }
            PagingStatus(list).padding(.vertical, 12)
        }
    }
}

/// 最上面的卡：现在的数和单位，右边今天的增减
private struct Summary: View {
    let amount: Int?
    let unit: String
    let today: Int?

    var body: some View {
        GroupCard {
            HStack(alignment: .bottom) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: amount.map { "\($0)" } ?? "").textStyle(.amount).foregroundStyle(Theme.onSurface)
                    Text(unit).textStyle(.labelLarge).foregroundStyle(Theme.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let today {
                    Text(verbatim: "今天 \(signed(today))").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
        }
    }
}

/// 一条记录：左边图标或头像，中间标题和几点几分，右边增减（加的是绿色）和余额
private struct RecordRow<Icon: View>: View {
    let title: String
    let time: Date?
    let change: Int
    let balance: Int
    let icon: Icon

    init(title: String, time: Date?, change: Int, balance: Int, @ViewBuilder icon: () -> Icon) {
        self.title = title
        self.time = time
        self.change = change
        self.balance = balance
        self.icon = icon()
    }

    var body: some View {
        HStack(spacing: recordIconGap) {
            icon
            VStack(alignment: .leading, spacing: 0) {
                Text(title).textStyle(.bodyLarge).foregroundStyle(Theme.onSurface)
                if let time {
                    Text(clockTime(time)).textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 0) {
                Text(signed(change)).textStyle(.titleMedium).foregroundStyle(change > 0 ? Theme.gained : Theme.onSurface)
                Text(verbatim: "余额 \(balance)").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
            }
        }
        .padding(.horizontal, recordPadding)
        .padding(.vertical, 11)
    }
}

/// 记录前面的圆形图标：图标用 accent，底从它淡化出来
private struct RecordBadge: View {
    let icon: Image
    let accent: ThemeColor

    var body: some View {
        icon.sized(recordGlyph)
            .foregroundStyle(accent)
            .frame(width: recordIcon, height: recordIcon)
            .background(Theme.accentTile(accent), in: Circle())
    }
}

/// 一条记录的占位：圆形图标、两行字、右边的数
private struct RecordBone: View {
    var body: some View {
        HStack(spacing: recordIconGap) {
            AvatarBone(size: recordIcon)
            VStack(alignment: .leading, spacing: 0) {
                TextBone(.bodyLarge).widthFraction(0.55)
                TextBone(.bodySmall).frame(width: 40)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            TextBone(.titleMedium).frame(width: 32)
        }
        .padding(.horizontal, recordPadding)
        .padding(.vertical, 11)
    }
}

/// 带正负号的数，减号用数学减号，和加号一样宽
private func signed(_ value: Int) -> String {
    if value > 0 { return "+\(value)" }
    if value < 0 { return "\u{2212}\(-value)" }
    return "0"
}
