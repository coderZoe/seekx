import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let stardustIcon: CGFloat = 16

/// 插入收款码的整页表单，照网页的收款码生成器，收款人是我自己，能生成时才能点生成
struct ReceivePage: View {
    let text: EditorBuffer
    let payments: Payments
    let onDone: () -> Void
    @State private var amount = ""
    @State private var refId = String(NodeSeek.newReceiveRefId())
    @State private var description = NodeSeek.defaultReceiveDescription
    @State private var onetime = false
    @FocusState private var amountFocused: Bool
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        let snippet = payments.snippet(refId: refId, description: description, amount: amount, onetime: onetime)
        InsertPage(title: "生成Stardust收款码", action: "生成付款码", actionEnabled: snippet != nil) {
            guard let snippet else { return }
            text.insert(snippet)
            modal.dismiss(then: onDone)
        } form: {
            SectionLabel("数额")
            FormField(text: $amount, placeholder: "请输入数额") {
                HStack(spacing: 4) {
                    Image(icon: .stardust).sized(stardustIcon).foregroundStyle(Theme.primary)
                    Text("星辰").textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant)
                }
                .padding(.trailing, 4)
            }
            .keyboardType(.numberPad)
            .focused($amountFocused)
            SectionLabel("Ref ID")
            FormField(text: $refId, placeholder: "请输入Ref ID (正整数)")
                .keyboardType(.numberPad)
            SectionLabel("备注")
            FormField(text: $description, placeholder: "请输入备注")
                .submitLabel(.done)
            FormSwitch("一次性付款", isOn: $onetime)
        }
        .onPresented { amountFocused = true }
    }
}
