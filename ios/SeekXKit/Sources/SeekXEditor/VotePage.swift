import SeekXCore
import SeekXUI
import SwiftUI

/// 投票的一个选项
private struct VoteOption: Identifiable {
    let id = UUID()
    var text = ""
}

/// 投票页里拿着键盘的那一格
private enum VoteFocus: Hashable {
    case title
    case option(UUID)
}

/// 插入投票的整页表单，照网页的投票编辑器：标题、选项、单选和公开投票，生成前确认一次
struct VotePage: View {
    let text: EditorBuffer
    @ObservedObject var votes: VoteMaker
    let onDone: () -> Void
    @State private var title = ""
    @State private var options = [VoteOption()]
    @State private var single = true
    @State private var isPublic = true
    @State private var problem: String?
    @State private var confirming = false
    @FocusState private var focus: VoteFocus?
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        InsertPage(title: "插入投票", action: "生成投票", actionBusy: votes.creating, onAction: check) {
            SectionLabel("标题")
            FormField(text: $title, placeholder: "请输入标题")
                .focused($focus, equals: .title)
                .submitLabel(.next)
                .onSubmit { focus = options.first.map { .option($0.id) } }
            SectionLabel("选项")
            ForEach($options) { $option in
                let last = option.id == options.last?.id
                FormField(text: $option.text) {
                    if options.count > 1 {
                        PlainIconButton("删除这个选项", action: { remove(option.id) }) {
                            Image(icon: .close).foregroundStyle(Theme.onSurfaceVariant)
                        }
                    }
                }
                .focused($focus, equals: .option(option.id))
                .submitLabel(last ? .done : .next)
                .onSubmit { focus = last ? nil : next(after: option.id) }
            }
            PlainTextButton("添加选项", icon: Image(icon: .add)) {
                let added = VoteOption()
                options.append(added)
                focus = .option(added.id)
            }
            FormSwitch("单选", isOn: $single)
            FormSwitch("公开投票", isOn: $isPublic)
            if let message = problem ?? votes.error {
                Text(message).textStyle(.bodyMedium).foregroundStyle(Theme.destructive)
            }
        }
        .modal(isPresented: $confirming) {
            let confirm = NodeSeek.voteConfirm
            AlertDialog(title: confirm.title, message: confirm.message, actions: [
                DialogAction(confirm.cancel),
                DialogAction(confirm.confirm) {
                    votes.create(into: text, title: title, multiple: !single, isPublic: isPublic, options: options.map(\.text))
                },
            ])
        }
        .onPresented { focus = .title }
        .onChange(of: votes.created) { _ in modal.dismiss(then: onDone) }
    }

    private func check() {
        problem = NodeSeek.voteProblem(title: title, options: options.map(\.text))
        if problem == nil { confirming = true }
    }

    private func remove(_ id: UUID) {
        options.removeAll { $0.id == id }
    }

    private func next(after id: UUID) -> VoteFocus? {
        guard let index = options.firstIndex(where: { $0.id == id }), options.indices.contains(index + 1) else { return nil }
        return .option(options[index + 1].id)
    }
}
