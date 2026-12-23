import SeekXUI
import SwiftUI

private let switchRowHeight: CGFloat = 52

/// 插入菜单里的工具：菜单里的名字和图标，和一个盖满整屏的生成页，生成的内容插到正文的光标处
enum InsertTool: String, CaseIterable, Identifiable {
    case vote, receive, lottery

    var id: Self { self }

    var label: String {
        switch self {
        case .vote: "投票"
        case .receive: "收款码"
        case .lottery: "抽奖"
        }
    }

    var icon: Image {
        switch self {
        case .vote: Image(editor: .vote)
        case .receive: Image(icon: .stardust)
        case .lottery: Image(editor: .lottery)
        }
    }

    /// 这次编辑里不能用时的原因，能用时为 nil：抽奖要先有帖子 ID
    func unavailableReason(_ session: EditorSession) -> String? {
        self == .lottery && session.postId == nil ? "先发帖获得帖子 ID，再编辑帖子插入抽奖信息" : nil
    }

    /// 生成页，放在 `risingPage` 里；生成好了插进 session 的正文，这一层撤下以后调 onDone 回到正文
    @ViewBuilder
    func page(_ session: EditorSession, tools: EditorTools, onDone: @escaping () -> Void) -> some View {
        switch self {
        case .vote: VotePage(text: session.text, votes: tools.voteMaker, onDone: onDone)
        case .receive: ReceivePage(text: session.text, payments: tools.payments, onDone: onDone)
        case .lottery:
            if let postId = session.postId { LotteryPage(text: session.text, postId: postId, onDone: onDone) }
        }
    }
}

/// 插入工具的生成页，放在 `risingPage` 里：从底下升起，顶栏左边关闭和标题，下面是能滚动的表单，最下面是整行宽的按钮
/// （action 是字，actionEnabled、actionBusy 是能不能点、在不在等）。iPad 上不超过页面的宽度、居中
struct InsertPage<Form: View>: View {
    let title: String
    let action: String
    var actionEnabled = true
    var actionBusy = false
    let onAction: () -> Void
    @ViewBuilder let form: () -> Form
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        ZStack {
            if modal.isShown {
                page.transition(.move(edge: .bottom))
            }
        }
    }

    private var page: some View {
        VStack(spacing: 0) {
            TopBar(centered: false, lined: true) {
                Text(title).textStyle(.titleLarge).lineLimit(1).padding(.leading, 4)
            } navigation: {
                PlainIconButton("关闭", action: { modal.dismiss() }) { Image(icon: .close) }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    form()
                    CapsuleButton(action, size: .large, look: .solid, busy: actionBusy, fills: true, action: onAction)
                        .disabled(!actionEnabled)
                        .padding(.top, 16)
                        .padding(.bottom, 8)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .pageWidth()
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.surface, ignoresSafeAreaEdges: .all)
    }
}

/// 表单里一项的名字，写在输入框上面
struct SectionLabel: View {
    let label: String

    init(_ label: String) {
        self.label = label
    }

    var body: some View {
        Text(label)
            .textStyle(.titleSmall)
            .foregroundStyle(Theme.onSurfaceVariant)
            .padding(.top, 12)
    }
}

/// 表单里一行开关，整行都能点
struct FormSwitch: View {
    let label: String
    @Binding var isOn: Bool

    init(_ label: String, isOn: Binding<Bool>) {
        self.label = label
        _isOn = isOn
    }

    var body: some View {
        ToggleRow(isOn: $isOn) {
            Text(label).textStyle(.bodyLarge).frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: switchRowHeight)
    }
}
