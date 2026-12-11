import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 找人的结果：members 为 nil 是还没搜过；搜新名字时换掉还没回来的那次
@Observable
final class MemberSearchModel {
    private(set) var members: [MemberSummary]?
    private(set) var error: String?
    private(set) var loading = false

    @ObservationIgnored private let source: Members
    @ObservationIgnored private var name = ""
    @ObservationIgnored private var task: Task<Void, Never>?

    init(source: Members) {
        self.source = source
    }

    isolated deinit {
        task?.cancel()
    }

    func search(_ name: String) {
        self.name = name
        retry()
    }

    func retry() {
        task?.cancel()
        error = nil
        loading = true
        task = Task { [weak self, source, name] in
            do {
                let members = try await source.find(name)
                guard !Task.isCancelled else { return }
                self?.members = members
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                self?.error = error.userMessage
            }
            self?.loading = false
        }
    }
}

/// 按用户名找人：名字里包含输入内容的都列出来，按键盘上的搜索才查，点一个人进他的主页
public struct MemberSearchScreen: View {
    private let forum: Forum
    private let onBack: () -> Void
    private let onOpenProfile: (_ uid: Int, _ name: String?) -> Void

    public init(forum: Forum, onBack: @escaping () -> Void, onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void) {
        self.forum = forum
        self.onBack = onBack
        self.onOpenProfile = onOpenProfile
    }

    public var body: some View {
        MemberSearchPage(members: forum.members, placeholder: "搜索用户名", onBack: onBack, onOpenProfile: onOpenProfile) { _ in EmptyView() }
    }
}

/// 搜要屏蔽的人：和找人一样按名字搜，每人卡片右边一个"屏蔽"，点卡片本身进主页；已经在名单里的是灰的"已屏蔽"，
/// 正在屏蔽时那个按钮转圈、别的不能点，名单还没取到时都不能点
public struct BlockSearchScreen: View {
    private let forum: Forum
    @ObservedObject private var blocks: Blocks
    private let onBack: () -> Void
    private let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    @State private var toasts: ToastState
    @State private var buttons: BlockButtons

    public init(forum: Forum, onBack: @escaping () -> Void, onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void) {
        self.forum = forum
        blocks = forum.blocks
        self.onBack = onBack
        self.onOpenProfile = onOpenProfile
        let toasts = ToastState()
        _toasts = State(initialValue: toasts)
        _buttons = State(initialValue: BlockButtons(blocks: forum.blocks) { toasts.show(.failed($0)) })
    }

    public var body: some View {
        MemberSearchPage(members: forum.members, placeholder: "搜索要屏蔽的用户", onBack: onBack, onOpenProfile: onOpenProfile) { member in
            let blocked = buttons.stateOf(member.uid)
            let busy = buttons.changing(member.uid)
            CapsuleButton(blocked == .yes ? "已屏蔽" : "屏蔽", size: .small, busy: busy) {
                if let name = member.name { buttons.block(member.uid, name: name) }
            }
            .disabled(!(blocked == .no && buttons.canChange(member.uid, name: member.name) && (!buttons.busy || busy)))
        }
        .overlay { ToastHost(toasts) }
        .task { forum.blocks.retryIfFailed() }
    }
}

/// 搜人页：上面是搜索框，下面是结果；trailing 是每人卡片右边放的东西
private struct MemberSearchPage<Trailing: View>: View {
    let onBack: () -> Void
    let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    let placeholder: String
    @ViewBuilder let trailing: (MemberSummary) -> Trailing
    @State private var model: MemberSearchModel
    @State private var scrolled = false

    init(
        members: Members,
        placeholder: String,
        onBack: @escaping () -> Void,
        onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void,
        @ViewBuilder trailing: @escaping (MemberSummary) -> Trailing
    ) {
        self.onBack = onBack
        self.onOpenProfile = onOpenProfile
        self.placeholder = placeholder
        self.trailing = trailing
        _model = State(initialValue: MemberSearchModel(source: members))
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBar(centered: false, lined: scrolled) {
                SubmitSearchField(placeholder: placeholder, onSearch: model.search)
            } navigation: {
                BackButton(action: onBack)
            }
            MemberResults(members: model.members, loading: model.loading, error: model.error, scrolled: $scrolled, onRetry: model.retry) {
                onOpenProfile($0.uid, $0.name)
            } trailing: { member in
                trailing(member)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .background(Theme.surface)
    }
}
