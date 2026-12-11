import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let rowPadding: CGFloat = 16
private let rowHeight: CGFloat = 60

/// 购买按钮的占位有多宽，高度和按钮一样，占的地方也和按钮一样（按钮四周留够手指点的地方）
private let buttonBoneWidth: CGFloat = 56
private let tagBoneWidth: CGFloat = 48

/// 还没取到时，购买和邀请码各画几行占位
private let boneRows = 2

/// 确认买邀请码时要写的：用哪种付，花多少，我有多少
private struct PendingPurchase {
    let payment: InvitePayment
    let cost: Int
    let have: Int
}

/// 邀请页的数据：价格和我的邀请码。页面第一次出现时取价格（同时重新读余额），邀请码的第一页由它的占位出现时取；
/// 下拉时都重新取，买完不管成没成都重新取邀请码
@Observable
final class InviteModel {
    let toasts = ToastState()
    let codes: PagedList<InviteCode, Int>

    /// 每种付法要多少，还没取到时为 nil
    private(set) var prices: [InvitePayment: Int]?

    /// 一次都没取到价格时的原因
    private(set) var pricesError: String?

    /// 正在买的那一种，没在买时为 nil
    private(set) var buying: InvitePayment?

    @ObservationIgnored private let invites: Invites
    @ObservationIgnored private var pricing: Task<Void, Never>?
    @ObservationIgnored private var opened = false

    init(invites: Invites) {
        self.invites = invites
        codes = PagedList(id: \.code, errorText: { $0.userMessage }) { [invites] page in
            let result = try await invites.codes(page)
            return (result.items, result.next)
        }
    }

    isolated deinit {
        pricing?.cancel()
    }

    func open() {
        guard !opened else { return }
        opened = true
        loadPrices()
    }

    func loadPrices() {
        pricesError = nil
        pricing?.cancel()
        pricing = Task { [weak self, invites] in
            do {
                let prices = try await invites.prices()
                self?.prices = prices
            } catch {
                self?.pricesFailed(error)
            }
        }
    }

    /// 下拉刷新：价格和邀请码都重新取，都取完才返回
    func refresh() async {
        loadPrices()
        await codes.refresh()
        await pricing?.value
    }

    /// 买一个：是用户自己要买的，页面关掉时已经发出的照样买完；页面还在时提示结果、重新取邀请码
    func buy(_ payment: InvitePayment) {
        guard buying == nil else { return }
        buying = payment
        Task { [weak self, invites] in
            do {
                try await invites.buy(payment)
                self?.toasts.show(.done("购买成功"))
            } catch {
                if !(error is CancellationError) { self?.toasts.show(.failed(error.userMessage)) }
            }
            self?.buying = nil
            self?.codes.reload()
        }
    }

    /// 已经有价格时（下拉重新取失败）留着原来的，只提示一次
    private func pricesFailed(_ error: Error) {
        guard !(error is CancellationError) else { return }
        if prices == nil { pricesError = error.userMessage } else { toasts.show(.failed(error.userMessage)) }
    }
}

/// 邀请好友，照网页的邀请页：上面用鸡腿或星辰买邀请码，下面是我的邀请码，没用过的点了复制
public struct InviteScreen: View {
    private let forum: Forum
    @ObservedObject private var wallet: Wallet
    private let onBack: () -> Void
    @State private var model: InviteModel
    @State private var confirming: PendingPurchase?
    @State private var scrolled = false

    public init(forum: Forum, onBack: @escaping () -> Void) {
        self.forum = forum
        wallet = forum.wallet
        self.onBack = onBack
        _model = State(initialValue: InviteModel(invites: forum.invites))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("邀请好友").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: model.refresh) { _ in
                LazyVStack(spacing: 0) {
                    Purchase(prices: model.prices, error: model.pricesError, buying: model.buying, balance: wallet.balance, onRetry: model.loadPrices) {
                        confirming = $0
                    }
                    CodeList(codes: model.codes) { Clipboard.copy($0.code, toasts: model.toasts) }
                }
                .padding(.bottom, 16)
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(model.toasts) }
        .task { model.open() }
        .modal(item: $confirming) { pending in
            AlertDialog(
                title: "买一个邀请码？",
                message: "花 \(pending.cost) 个\(pending.payment.unit)，买完剩 \(pending.have - pending.cost) 个。买了不能退回。",
                actions: [DialogAction("取消"), DialogAction("购买") { model.buy(pending.payment) }]
            )
        }
    }
}

/// 买一个邀请码：取到价格和余额前是占位，价格一次都没取到时写原因和重试；站点一种都没开放时整块不显示
private struct Purchase: View {
    let prices: [InvitePayment: Int]?
    let error: String?
    let buying: InvitePayment?
    let balance: Balance?
    let onRetry: () -> Void
    let onBuy: (PendingPurchase) -> Void

    var body: some View {
        if prices?.isEmpty != true {
            GroupTitle("买一个邀请码")
            if let prices, let balance {
                let offered = InvitePayment.allCases.compactMap { payment in prices[payment].map { (payment, $0) } }
                GroupCard {
                    ForEach(Array(offered.enumerated()), id: \.element.0) { index, offer in
                        if index > 0 { SettingDivider() }
                        BuyRow(payment: offer.0, cost: offer.1, have: balance[offer.0], buying: buying, onBuy: onBuy)
                    }
                }
            } else if let error {
                ListNote(error, action: "重试", perform: onRetry).padding(.vertical, 12)
            } else {
                Skeleton {
                    GroupCard { BoneRows { BuyBone() } }
                }
            }
        }
    }
}

/// 我的邀请码：第一页没到时是占位，没有时写一句，有时一个码一行，最后是加载中、出错或到底了
private struct CodeList: View {
    @ObservedObject var codes: PagedList<InviteCode, Int>
    let onCopy: (InviteCode) -> Void

    var body: some View {
        let items = codes.items
        GroupTitle("我的邀请码")
        if codes.waitingFirst {
            Skeleton {
                GroupCard { BoneRows { CodeBone() } }
            }
            .loadsMoreWhenShown(codes)
        } else if items.isEmpty {
            if let error = codes.error {
                ListNote(error, action: "重试", perform: codes.loadMore).padding(.vertical, 12)
            } else {
                GroupCard {
                    Text("还没有邀请码")
                        .textStyle(.bodyMedium)
                        .foregroundStyle(Theme.onSurfaceVariant)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, rowPadding)
                        .padding(.vertical, 22)
                }
            }
        } else {
            ForEach(Array(items.enumerated()), id: \.element.code) { index, code in
                CodeRow(code: code, first: index == 0, last: index == items.count - 1, onCopy: onCopy)
                    .loadsMore(codes, at: index, of: items.count)
            }
            PagingStatus(codes).padding(.vertical, 12)
        }
    }
}

/// 一种付法：花多少、我有多少（不够时写还差多少），右边是购买按钮。不够时、正在买的时候按钮不能再点，正在买的那个按钮里转圈
private struct BuyRow: View {
    let payment: InvitePayment
    let cost: Int
    let have: Int
    let buying: InvitePayment?
    let onBuy: (PendingPurchase) -> Void

    var body: some View {
        let short = cost - have
        let busy = buying == payment
        let buyingOther = buying != nil && !busy
        InviteRow {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "用 \(cost) 个\(payment.unit)").textStyle(.bodyLarge).foregroundStyle(Theme.onSurface)
                Caption(short > 0 ? "我有 \(have) 个，还差 \(short) 个" : "我有 \(have) 个")
            }
        } trailing: {
            CapsuleButton("购买", size: .small, busy: busy) { onBuy(PendingPurchase(payment: payment, cost: cost, have: have)) }
                .disabled(short > 0 || buyingOther)
        }
    }
}

/// 一个邀请码：码和创建时间，右边写能不能用。没用过的整行能点，点了复制
private struct CodeRow: View {
    let code: InviteCode
    let first: Bool
    let last: Bool
    let onCopy: (InviteCode) -> Void

    var body: some View {
        GroupRow(first: first, last: last, action: code.used ? nil : { onCopy(code) }) {
            InviteRow {
                VStack(alignment: .leading, spacing: 0) {
                    Text(code.code)
                        .textStyle(.bodyLarge.fixedWidth)
                        .foregroundStyle(code.used ? Theme.outline : Theme.onSurface)
                    if let created = code.created {
                        Caption("\(dayTitle(created)) \(clockTime(created)) 创建")
                    }
                }
            } trailing: {
                if code.used {
                    Tag("已使用", color: Theme.outline, background: Theme.fill)
                } else {
                    Tag("点按复制", color: Theme.available, background: Theme.accentTile(Theme.available))
                }
            }
        }
    }
}

/// 邀请页的一行：左边两行字，右边按钮或标签。字大或屏幕窄、一行放不下时右边换到下一行靠右
private struct InviteRow<Leading: View, Trailing: View>: View {
    let leading: Leading
    let trailing: Trailing

    init(@ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        SplitRow(lineGap: 6) {
            leading
            trailing
        }
        .padding(.horizontal, rowPadding)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, minHeight: rowHeight)
    }
}

private struct Caption: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text).textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
    }
}

/// 占位的几行，中间有细线
private struct BoneRows<Row: View>: View {
    let row: () -> Row

    init(@ViewBuilder row: @escaping () -> Row) {
        self.row = row
    }

    var body: some View {
        ForEach(0..<boneRows, id: \.self) { index in
            if index > 0 { SettingDivider() }
            row()
        }
    }
}

private struct BuyBone: View {
    var body: some View {
        InviteRow {
            VStack(alignment: .leading, spacing: 0) {
                TextBone(.bodyLarge).frame(width: 110)
                TextBone(.bodySmall).frame(width: 72)
            }
        } trailing: {
            Bone(Capsule())
                .frame(width: buttonBoneWidth, height: ButtonSize.small.height)
                .minimumTapTarget()
        }
    }
}

private struct CodeBone: View {
    var body: some View {
        InviteRow {
            VStack(alignment: .leading, spacing: 0) {
                TextBone(.bodyLarge).frame(width: 160)
                TextBone(.bodySmall).frame(width: 96)
            }
        } trailing: {
            TagBone(width: tagBoneWidth)
        }
    }
}

extension InvitePayment {
    /// 写在数目后面的单位
    fileprivate var unit: String {
        switch self {
        case .coin: "鸡腿"
        case .stardust: "星辰"
        }
    }
}
