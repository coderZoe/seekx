import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let switchRowHeight: CGFloat = 52
private let stardustIcon: CGFloat = 16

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

/// 在正文里插入投票：先在站点创建，拿到编号后插到光标处。创建后不能修改
final class VoteMaker: ObservableObject {
    @Published private(set) var creating = false
    /// 上一次没建成的原因，再建时清掉
    @Published private(set) var error: String?
    /// 建好的次数，每建好一个加一；投票页看到它变了就关掉
    @Published private(set) var created = 0

    private let votes: Votes

    init(votes: Votes) {
        self.votes = votes
    }

    func create(into text: EditorBuffer, title: String, multiple: Bool, isPublic: Bool, options: [String]) {
        guard !creating else { return }
        error = nil
        creating = true
        Task { [weak self, votes] in
            do {
                let id = try await votes.create(
                    title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                    multiple: multiple,
                    isPublic: isPublic,
                    options: options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                )
                text.insert(NodeSeek.voteSnippet(id))
                self?.created += 1
            } catch is CancellationError {
            } catch {
                self?.error = error.userMessage
            }
            self?.creating = false
        }
    }
}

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
private struct VotePage: View {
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

/// 插入收款码的整页表单，照网页的收款码生成器，收款人是我自己，能生成时才能点生成
private struct ReceivePage: View {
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

/// 插入抽奖的整页表单，点"生成链接"照网页检查，填好了把开奖链接插到光标处
private struct LotteryPage: View {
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

/// 抽奖信息的表单，照网页抽奖页的"抽奖信息"：主题帖ID、开奖时间（毫秒）、奖品数目、起始楼层、楼层去重；和网页一样开奖时间默认现在、起始楼层 1、勾上楼层去重；
/// problem 是上次生成没过检查时网页的原话
public final class LotteryForm: ObservableObject {
    @Published public var post: String
    @Published public var revealTime: Int
    @Published public var count = ""
    @Published public var start = "1"
    @Published public var removeDuplicated = true
    @Published public private(set) var problem: String?
    /// 开奖时间的滚轮开着
    @Published var picking = false

    /// postId 是先填好的主题帖ID，没有时空着
    public init(postId: Int?) {
        post = postId.map(String.init) ?? ""
        revealTime = Int(Date.now.timeIntervalSince1970 * 1000)
    }

    /// 照网页点"生成链接"时的检查：填好了返回这次抽奖，没填好时记下原因、返回 nil
    public func generate() -> LotteryDraw? {
        problem = NodeSeek.lotteryProblem(post: post, count: count, start: start)
        return NodeSeek.lotteryDraw(post: post, revealTime: revealTime, count: count, start: start, removeDuplicated: removeDuplicated)
    }
}

/// 抽奖信息的几项，排在能滚动的表单里，最后是没过检查的原因；开奖时间点了打开滚轮
public struct LotteryFields: View {
    @ObservedObject private var form: LotteryForm

    public init(form: LotteryForm) {
        self.form = form
    }

    public var body: some View {
        SectionLabel("主题帖ID")
        FormField(text: $form.post).keyboardType(.numberPad)
        SectionLabel("开奖时间")
        FieldBox(action: { form.picking = true }) {
            Text(NodeSeek.lotteryTimeText(form.revealTime)).textStyle(.bodyLarge).frame(maxWidth: .infinity, alignment: .leading)
            Image(icon: .dateRange).sized(24).foregroundStyle(Theme.onSurfaceVariant)
        }
        .accessibilityHint("选择开奖时间")
        .modal(isPresented: $form.picking) {
            DateTimePanel(title: "开奖时间", initial: Date(timeIntervalSince1970: TimeInterval(form.revealTime) / 1000)) { chosen in
                form.revealTime = Int(chosen.timeIntervalSince1970 * 1000)
            }
        }
        SectionLabel("奖品数目")
        FormField(text: $form.count).keyboardType(.numberPad)
        SectionLabel("起始楼层")
        FormField(text: $form.start).keyboardType(.numberPad)
        FormSwitch("楼层去重", isOn: $form.removeDuplicated)
        if let problem = form.problem {
            Text(problem).textStyle(.bodyMedium).foregroundStyle(Theme.destructive)
        }
    }
}

/// 选日期和时间的底部面板：标题，系统的滚轮（年月日、时分），下面是"完成"；点外面或往下拖是不改
private struct DateTimePanel: View {
    let title: String
    let onDone: (Date) -> Void
    @State private var chosen: Date
    @EnvironmentObject private var modal: ModalPresentation

    init(title: String, initial: Date, onDone: @escaping (Date) -> Void) {
        self.title = title
        self.onDone = onDone
        _chosen = State(initialValue: initial)
    }

    var body: some View {
        BottomPanel {
            VStack(spacing: 8) {
                Text(title).textStyle(.titleMedium).foregroundStyle(Theme.onSurface)
                DatePicker(title, selection: $chosen, displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                CapsuleButton("完成", size: .large, look: .solid, fills: true) {
                    onDone(chosen)
                    modal.dismiss()
                }
            }
        }
    }
}
