import SeekXCore
import SeekXUI
import SwiftUI

private let payeeAvatar: CGFloat = 44
private let titleIcon: CGFloat = 16
private let amountIcon: CGFloat = 21
private let memoRadius: CGFloat = 14
private let resultMark: CGFloat = 56
private let resultIcon: CGFloat = 30

/// 按收款码付款的面板，从底部升起，内容和字照网页付款页：确认收款人时先占位，确认时是标题和 Ref、收款人和数额、完整的备注、"取消""确认转账"，
/// 付完换成结果；正在付款时不能关
struct PaymentPanel: View {
    let payment: Payment
    let onConfirm: () -> Void
    let onClose: () -> Void

    var body: some View {
        BottomPanel(dismissible: !sending) {
            switch payment.step {
            case .preparing:
                Skeleton { PreparingBones() }
            case .confirming(let receiver, let sending):
                PaymentConfirm(code: payment.code, receiver: receiver, sending: sending, onConfirm: onConfirm, onClose: onClose)
            case .done(let outcome, let message):
                PaymentResult(outcome: outcome, message: message, onClose: onClose)
            }
        }
    }

    /// 点了"确认转账"、在等站点：这时不能关
    private var sending: Bool {
        if case .confirming(_, true) = payment.step { true } else { false }
    }
}

/// 确认这一步：标题和 Ref，收款人和数额，备注，"取消""确认转账"
private struct PaymentConfirm: View {
    let code: ReceiveCode
    let receiver: String?
    let sending: Bool
    let onConfirm: () -> Void
    let onClose: () -> Void
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(icon: .stardust).sized(titleIcon).foregroundStyle(Theme.primary)
                Text("Stardust 转账确认").textStyle(.titleMedium).frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: "Ref: \(code.refId)").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
            }
            HStack(spacing: 12) {
                Avatar(uid: code.memberId, size: payeeAvatar)
                VStack(alignment: .leading, spacing: 0) {
                    // 名字太长时先省略名字，uid 留着
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text(nameOrUid(receiver, code.memberId)).textStyle(.titleMedium)
                        Text(verbatim: " (uid:\(code.memberId))").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
                            .layoutPriority(1)
                    }
                    .lineLimit(1)
                    Text("收款人").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 4) {
                    Text(verbatim: "\(code.amount)").textStyle(.amount).fontWeight(.bold)
                    Image(icon: .stardust).sized(amountIcon).foregroundStyle(Theme.primary).accessibilityLabel("星辰")
                }
            }
            .padding(.top, 20)
            if !code.description.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("备注").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
                    Text(code.description).textStyle(.bodyLarge)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Theme.surfaceContainerHighest, in: RoundedRectangle(cornerRadius: memoRadius))
                .padding(.top, 16)
            }
            HStack(spacing: 10) {
                CapsuleButton("取消", size: .large, fills: true) { modal.dismiss(then: onClose) }
                    .disabled(sending)
                CapsuleButton("确认转账", size: .large, look: .solid, busy: sending, fills: true, action: onConfirm)
            }
            .padding(.top, 20)
        }
        .foregroundStyle(Theme.onSurface)
    }
}

/// 付完的结果：圆底上一个对勾或叉，说法照付款页，下面一个"关闭"
private struct PaymentResult: View {
    let outcome: PaymentOutcome
    let message: String
    let onClose: () -> Void
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        let paid = outcome == .paid
        VStack(spacing: 0) {
            Image(icon: paid ? .check : .close)
                .sized(resultIcon)
                .foregroundStyle(paid ? Theme.gained : Theme.destructive)
                .frame(width: resultMark, height: resultMark)
                .background(paid ? Theme.doneTile : Theme.destructiveTile, in: Circle())
            Text(outcome.title)
                .textStyle(.titleLarge)
                .foregroundStyle(Theme.onSurface)
                .padding(.top, 14)
            Text(message)
                .textStyle(.bodyMedium)
                .foregroundStyle(Theme.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
            CapsuleButton("关闭", size: .large, fills: true) { modal.dismiss(then: onClose) }
                .padding(.top, 24)
        }
        .frame(maxWidth: .infinity)
    }
}

/// 向站点确认收款人时的占位，摆法和确认时一样，换成真的内容时不跳
private struct PreparingBones: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                TextBone(.titleMedium).frame(width: 150)
                Spacer(minLength: 0)
                TextBone(.bodySmall).frame(width: 84)
            }
            HStack(spacing: 12) {
                Bone(Circle()).frame(width: payeeAvatar, height: payeeAvatar)
                VStack(alignment: .leading, spacing: 0) {
                    TextBone(.titleMedium).frame(width: 140)
                    TextBone(.bodySmall).frame(width: 44)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                TextBone(.amount).frame(width: 48)
            }
            .padding(.top, 20)
            Bone(RoundedRectangle(cornerRadius: memoRadius)).frame(height: 64).padding(.top, 16)
            HStack(spacing: 10) {
                Bone(Capsule()).frame(height: 50)
                Bone(Capsule()).frame(height: 50)
            }
            .padding(.top, 20)
        }
        .accessibilityHidden(true)
    }
}
