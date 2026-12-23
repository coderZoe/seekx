import Combine
import Foundation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 付款面板走到哪一步，和网页付款页一样：向站点确认收款人、等用户确认、付完了
enum PaymentStep: Equatable {
    case preparing
    /// receiver 是站点确认的收款人名字，站点没给时为 nil；sending 是点了"确认转账"、在等站点
    case confirming(receiver: String?, sending: Bool)
    /// 付完的结果，message 照付款页：成功时固定一句，失败时是站点的原话；说不准时让用户去核对
    case done(PaymentOutcome, message: String)
}

/// 付成了，没付成，或者没等到站点的回话、付没付说不准
enum PaymentOutcome {
    case paid, failed, unanswered

    var title: String {
        switch self {
        case .paid: "转账成功"
        case .failed: "转账失败"
        case .unanswered: "没收到站点的回复"
        }
    }
}

/// 正在进行的一次付款
struct Payment: Identifiable {
    let id = UUID()
    let code: ReceiveCode
    var step: PaymentStep
}

/// 付款页成功时的原话
private let paidMessage = "转账已完成，点击关闭转账窗口"

private let checkRecords = "请先到星辰记录里核对"

/// 帖子里的收款码：卡片第一次显示时查付款情况；点"付款"后先向站点确认收款人，用户确认后付款，付款面板关掉后重新查那张卡的付款情况
final class PostPayments: ObservableObject {
    @Published private var stats: [ReceiveCode: ReceiveStats] = [:]
    /// 打开着的付款面板，没打开时为 nil
    @Published private(set) var current: Payment?

    private let payments: Payments
    private var loading: Set<ReceiveCode> = []

    init(payments: Payments) {
        self.payments = payments
    }

    func stats(_ code: ReceiveCode) -> ReceiveStats? {
        stats[code]
    }

    /// 卡片显示时调用，查到过就不再查。哪一项查不到时那一项空着，和网页一样
    func load(_ code: ReceiveCode) {
        if stats[code] == nil { refresh(code) }
    }

    func pay(_ code: ReceiveCode) {
        guard current == nil else { return }
        let started = Payment(code: code, step: .preparing)
        current = started
        Task { [weak self, payments] in
            let step = await Self.attempt { PaymentStep.confirming(receiver: try await payments.prepare(code), sending: false) }
            if self?.current?.id == started.id { self?.current?.step = step }
        }
    }

    /// 用户在面板里点了"确认转账"
    func confirm() {
        guard let payment = current, case .confirming(let receiver, false) = payment.step else { return }
        current?.step = .confirming(receiver: receiver, sending: true)
        Task { [weak self, payments] in
            let done = await Self.attempt {
                try await payments.pay(payment.code)
                return PaymentStep.done(.paid, message: paidMessage)
            }
            if self?.current?.id == payment.id { self?.current?.step = done }
        }
    }

    /// 面板关掉了：取消、看完结果，或者还在确认收款人时就关了
    func close() {
        guard let code = current?.code else { return }
        current = nil
        refresh(code)
    }

    private func refresh(_ code: ReceiveCode) {
        guard loading.insert(code).inserted else { return }
        Task { [weak self, payments] in
            let stats = await payments.stats(code)
            self?.stats[code] = stats
            self?.loading.remove(code)
        }
    }

    /// 做一步，站点拒绝或出错时换成失败的结果，说法用站点的原话；转没转说不准时让用户先去核对
    private static func attempt(_ step: () async throws -> PaymentStep) async -> PaymentStep {
        do {
            return try await step()
        } catch {
            return error.isUnanswered ? .done(.unanswered, message: checkRecords) : .done(.failed, message: error.userMessage)
        }
    }
}

/// 帖子正文里的收款码：登录后第一次显示时查付款情况、有"付款"按钮；没登录时只有收款码自带的内容
struct PostReceiveCard: View {
    let code: ReceiveCode
    @ObservedObject var payments: PostPayments
    let loggedIn: Bool

    var body: some View {
        ReceiveCard(code: code, stats: payments.stats(code), statsShown: loggedIn, onPay: loggedIn ? { payments.pay(code) } : nil)
            .task(id: code) {
                if loggedIn { payments.load(code) }
            }
    }
}
