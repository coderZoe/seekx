import SeekXCore
import SeekXUI
import SwiftUI

/// 插入抽奖的整页表单，点"生成链接"照网页检查，填好了把开奖链接插到光标处
struct LotteryPage: View {
    let text: EditorBuffer
    let onDone: () -> Void
    @State private var form: LotteryForm
    @EnvironmentObject private var modal: ModalPresentation

    init(text: EditorBuffer, postId: Int, onDone: @escaping () -> Void) {
        self.text = text
        self.onDone = onDone
        _form = State(initialValue: LotteryForm(postId: postId))
    }

    var body: some View {
        InsertPage(title: "抽奖信息", action: "生成链接") {
            guard let draw = form.generate() else { return }
            text.insert(NodeSeek.lotterySnippet(draw))
            modal.dismiss(then: onDone)
        } form: {
            LotteryFields(form: form)
        }
    }
}
