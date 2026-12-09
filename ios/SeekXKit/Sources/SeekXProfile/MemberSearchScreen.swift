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
    private let onBack: () -> Void
    private let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    @State private var model: MemberSearchModel
    @State private var scrolled = false

    public init(forum: Forum, onBack: @escaping () -> Void, onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void) {
        self.onBack = onBack
        self.onOpenProfile = onOpenProfile
        _model = State(initialValue: MemberSearchModel(source: forum.members))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(centered: false, lined: scrolled) {
                SubmitSearchField(placeholder: "搜索用户名", onSearch: model.search)
            } navigation: {
                BackButton(action: onBack)
            }
            MemberResults(members: model.members, loading: model.loading, error: model.error, scrolled: $scrolled, onRetry: model.retry) {
                onOpenProfile($0.uid, $0.name)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .background(Theme.surface)
    }
}
