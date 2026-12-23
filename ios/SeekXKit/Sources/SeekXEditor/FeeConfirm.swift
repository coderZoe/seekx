import Combine
import SeekXUI
import SwiftUI

/// 发出去之前的扣费确认：有扣费说明时先弹确认框（`feeAlert`），点"继续"才发
public final class FeeConfirm: ObservableObject {
    /// 在问的这一次：扣费说明和点"继续"后发出去的事，没弹框时为 nil
    @Published fileprivate(set) var pending: PendingFee?

    public init() {}

    /// fee 为 nil 时直接 send，否则弹框问过再 send
    public func check(_ fee: String?, send: @escaping () -> Void) {
        guard let fee else { return send() }
        pending = PendingFee(fee: fee, send: send)
    }

    fileprivate func close() {
        pending = nil
    }
}

/// 一次要问的扣费：确认框收起以后才做"继续"，所以框里拿着要发的事本身
struct PendingFee {
    let fee: String
    let send: () -> Void
}

extension View {
    /// `FeeConfirm` 要问时弹出的确认框
    public func feeAlert(_ confirm: FeeConfirm) -> some View {
        modifier(FeeAlertModifier(confirm: confirm))
    }
}

private struct FeeAlertModifier: ViewModifier {
    @ObservedObject var confirm: FeeConfirm

    func body(content: Content) -> some View {
        content.modal(item: Binding(get: { confirm.pending }, set: { if $0 == nil { confirm.close() } })) { pending in
            AlertDialog(title: "确认", message: pending.fee, actions: [DialogAction("取消"), DialogAction("继续", action: pending.send)])
        }
    }
}
