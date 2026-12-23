import Combine
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 我的关注或粉丝名单
public enum FollowTab: Hashable, Sendable {
    case following, followers

    var title: String {
        switch self {
        case .following: "关注"
        case .followers: "粉丝"
        }
    }

    var emptyText: String {
        switch self {
        case .following: "还没有关注任何人"
        case .followers: "还没有粉丝"
        }
    }
}

/// 一份名单：页面第一次出现时取，members 为 nil 是还没取到
final class FollowListModel: ObservableObject {
    @Published private(set) var members: [MemberSummary]?
    @Published private(set) var error: String?
    @Published private(set) var loading = false
    let toasts = ToastState()

    private let fetch: () async throws -> [MemberSummary]
    private var task: Task<Void, Never>?
    private var opened = false

    init(members: Members, tab: FollowTab) {
        fetch = switch tab {
        case .following: { try await members.following() }
        case .followers: { try await members.followers() }
        }
    }

    isolated deinit {
        task?.cancel()
    }

    func open() {
        guard !opened else { return }
        opened = true
        load()
    }

    /// 下拉刷新：重新取名单，取完再返回
    func refresh() async {
        load()
        await task?.value
    }

    /// 取名单；又开始了新的一次时，这一次的结果不算数。已经有名单时没取到，名单不动，只提示一句
    func load() {
        task?.cancel()
        error = nil
        loading = true
        task = Task { [weak self, fetch] in
            do {
                let members = try await fetch()
                guard !Task.isCancelled else { return }
                self?.members = members
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                if self?.members == nil { self?.error = error.userMessage } else { self?.toasts.show(.failed(error.userMessage)) }
            }
            self?.loading = false
        }
    }
}

/// 我关注的人或关注我的人。站点只给登录的账号看自己的名单，一次给出全部；下拉刷新重新取
public struct FollowListScreen: View {
    private let tab: FollowTab
    private let onBack: () -> Void
    private let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    @StateObject private var model: FollowListModel
    @State private var scrolled = false

    public init(forum: Forum, tab: FollowTab, onBack: @escaping () -> Void, onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void) {
        self.tab = tab
        self.onBack = onBack
        self.onOpenProfile = onOpenProfile
        _model = StateObject(wrappedValue: FollowListModel(members: forum.members, tab: tab))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled) {
                Text(tab.title).textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: model.refresh) { _ in
                if model.members?.isEmpty ?? true, model.loading {
                    MemberListBone().fillsScrollViewport()
                } else if let error = model.error {
                    StatusView(icon: Image(icon: .warning), title: "名单读取失败", detail: error, action: StatusAction("重试", action: model.load))
                        .fillsScrollViewport()
                } else if let members = model.members {
                    if members.isEmpty {
                        StatusView(icon: Image(icon: .person), title: tab.emptyText).fillsScrollViewport()
                    } else {
                        MemberList(members) { onOpenProfile($0.uid, $0.name) }
                    }
                }
            }
        }
        .background(Theme.surface)
        .overlay { ToastHost(model.toasts) }
        .task { model.open() }
    }
}
