import Combine
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let quickAmounts = [1, 10, 50]
private let maxDigits = 9
private let receiverAvatar: CGFloat = 36

/// 数额字大，上下多留一点
private let amountPadding: CGFloat = 14
private let chipRadius: CGFloat = 10

/// 一次转账：填好数额先向站点确认收款人，用户在确认框里同意后才转出；打开时让钱包重新读一次余额。
/// 转出是用户自己点的，面板关掉时已经发出的照样做完
final class TransferModel: ObservableObject {
    let uid: Int

    /// 输入框里的文字，只有数字
    @Published private(set) var input = ""

    /// 正在向站点确认收款人或转出，这时面板不能关
    @Published private(set) var busy = false

    @Published private(set) var error: String?

    /// 站点确认的收款人名字，有它时显示确认框
    @Published var receiver: String?

    /// 转出去了，面板收起
    @Published private(set) var sent = false

    private let wallet: Wallet
    private let onSent: (Int) -> Void

    init(wallet: Wallet, uid: Int, onSent: @escaping (Int) -> Void) {
        self.wallet = wallet
        self.uid = uid
        self.onSent = onSent
    }

    /// 我现在的星辰数，还不知道时为 nil
    var stardust: Int? { wallet.balance?.stardust }

    /// 能转出的数额，输入为空、为 0、超过余额或还不知道余额时为 nil
    var amount: Int? {
        guard let value = Int(input), let stardust, value >= 1, value <= stardust else { return nil }
        return value
    }

    /// 面板出现时重新读一次余额
    func open() {
        Task { [weak self, wallet] in
            do {
                try await wallet.refresh()
            } catch {
                if !(error is CancellationError) { self?.error = error.userMessage }
            }
        }
    }

    func enter(_ text: String) {
        input = String(text.filter { $0.isASCII && $0.isNumber }.drop { $0 == "0" }.prefix(maxDigits))
        error = nil
    }

    func prepare() {
        guard amount != nil, !busy else { return }
        error = nil
        busy = true
        Task { [weak self, wallet, uid] in
            do {
                let name = try await wallet.prepareTransfer(uid)
                self?.receiver = name
            } catch {
                if !(error is CancellationError) { self?.error = error.userMessage }
            }
            self?.busy = false
        }
    }

    func confirm() {
        guard let value = amount, !busy else { return }
        receiver = nil
        busy = true
        Task { [weak self, wallet, uid] in
            do {
                try await wallet.transfer(uid, amount: value)
                self?.sent = true
                self?.onSent(value)
            } catch {
                if !(error is CancellationError) { self?.error = error.userMessage }
            }
            self?.busy = false
        }
    }
}

/// 给一个人转星辰的面板，放在 `.modal` 里：收款人、数额、常用数额、我的余额和转账按钮，数额框打开就拿到焦点；转出后收起
struct TransferPanel: View {
    @ObservedObject var model: TransferModel
    /// 能转多少跟着我的星辰
    @ObservedObject var wallet: Wallet
    let name: String
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        let stardust = model.stardust
        BottomPanel(dismissible: !model.busy) {
            HStack(spacing: 10) {
                Avatar(uid: model.uid, size: receiverAvatar)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: "转账给 \(name)").textStyle(.titleLarge).lineLimit(1)
                    Text(verbatim: "uid \(model.uid)").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
                }
            }
            AmountField(input: model.input, onInput: model.enter)
                .padding(.top, 20)
            HStack(spacing: 8) {
                ForEach(quickAmounts, id: \.self) { value in
                    QuickAmount(label: String(value), selected: model.input == String(value)) { model.enter(String(value)) }
                }
                QuickAmount(label: "全部", selected: stardust.map { $0 > 0 && model.input == String($0) } ?? false) {
                    if let stardust { model.enter(String(stardust)) }
                }
            }
            .padding(.top, 14)
            HStack {
                Text(verbatim: stardust.map { "我的星辰 \($0)" } ?? "").frame(maxWidth: .infinity, alignment: .leading)
                Text("转出后不可退回")
            }
            .textStyle(.bodySmall)
            .foregroundStyle(Theme.onSurfaceVariant)
            .padding(.top, 8)
            if let error = model.error {
                Text(error).textStyle(.bodySmall).foregroundStyle(Theme.destructive).padding(.top, 8)
            }
            CapsuleButton("转账", size: .large, look: .solid, busy: model.busy, fills: true, action: model.prepare)
                .disabled(model.amount == nil)
                .padding(.top, 22)
        }
        .onChange(of: model.sent) { sent in
            if sent { modal.dismiss() }
        }
        .modal(item: Binding(get: { model.receiver }, set: { model.receiver = $0 })) { receiver in
            TransferConfirm(amount: model.input, receiver: receiver, onConfirm: model.confirm)
        }
    }
}

/// 数额输入框：大号数字，后面写着"星辰"，用数字键盘；所在的盖层出现完了就拿到焦点
private struct AmountField: View {
    let input: String
    let onInput: (String) -> Void
    @FocusState private var focused: Bool

    var body: some View {
        FieldBox {
            TextField(text: Binding(get: { input }, set: onInput), prompt: Text(verbatim: "0").foregroundColor(Theme.outline.color)) { EmptyView() }
                .textStyle(.amount)
                .foregroundStyle(Theme.onSurface)
                .tint(Theme.primary)
                .keyboardType(.numberPad)
                .focused($focused)
                .padding(.vertical, amountPadding)
                .frame(maxWidth: .infinity)
            Text("星辰").textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant)
        }
        // 盖层还在出现的途中时要焦点会被丢掉，出现完了再要
        .onPresented { focused = true }
    }
}

/// 常用数额的一格，选中时是主色的淡底
private struct QuickAmount: View {
    let label: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .textStyle(.bodyMedium)
                .foregroundStyle(selected ? Theme.onPrimaryContainer : Theme.onSurface)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(selected ? Theme.primaryContainer : Theme.fill, in: RoundedRectangle(cornerRadius: chipRadius))
                .contentShape(Rectangle())
        }
        .buttonStyle(.fade)
        .minimumTapTarget()
    }
}

/// 和网页的确认框说法一致，数额后面是星辰的图标；名字用站点确认时返回的
private struct TransferConfirm: View {
    let amount: String
    let receiver: String
    let onConfirm: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        AlertDialog(title: "是否转账星辰币？", actions: [DialogAction("取消"), DialogAction("确认", action: onConfirm)]) {
            (Text(verbatim: "转账 \(amount) ")
                + Text(icon: .stardust, size: TextStyle.compactBody.size * typeSize.textScale).foregroundColor(Theme.primary.color)
                + Text(verbatim: " 给 \(receiver)，不可退回"))
                .textStyle(.compactBody)
                .foregroundStyle(Theme.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Text(verbatim: "转账 \(amount) 星辰给 \(receiver)，不可退回"))
        }
    }
}
