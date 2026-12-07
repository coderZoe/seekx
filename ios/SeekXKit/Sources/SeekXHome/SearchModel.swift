import Observation
import SeekXCore
import SeekXData
import SeekXUI

/// 首页搜索：框里的字和搜什么、正在看哪次搜索的结果（帖子或人）、搜索历史在不在删除状态。和搜索层一起建、一起去掉
@Observable
final class SearchModel {
    private(set) var input = ""
    private(set) var scope = SearchScope.posts(category: nil)

    /// 正在看结果的那次搜索，nil 是在打字、看搜索历史
    private(set) var shown: SearchEntry?

    /// 搜索历史在删除状态：每条带 ×，点条目不搜
    var editingHistory = false

    @ObservationIgnored private(set) var posts: PagedList<PostSummary, Int>!

    /// 找到的人，nil 是还没找过
    private(set) var members: [MemberSummary]?
    private(set) var membersError: String?
    private(set) var membersLoading = false

    @ObservationIgnored private let forum: Forum
    @ObservationIgnored private var finding: Task<Void, Never>?

    init(forum: Forum) {
        self.forum = forum
        posts = PagedList(id: \.id, errorText: { $0.userMessage }) { [weak self] page in
            guard let entry = self?.shown, case .posts(let category) = entry.scope else { throw CancellationError() }
            let result = try await forum.posts.search(query: entry.query, category: category, page: page)
            return (result.items, result.next)
        }
    }

    isolated deinit {
        finding?.cancel()
    }

    /// 打字；正在看结果时回到打字的样子
    func edit(_ text: String) {
        input = text
        if shown != nil { backToTyping() }
    }

    /// 按键盘上的搜索：搜框里去掉首尾空格的字，空的不搜
    func submit() {
        let query = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty { search(SearchEntry(query: query, scope: scope)) }
    }

    /// 点搜索历史里的一条：把词和种类填回去直接搜
    func pick(_ entry: SearchEntry) {
        input = entry.query
        scope = entry.scope
        search(entry)
    }

    /// 换搜什么；正在看结果时用同一个词按新的种类重搜
    func choose(_ next: SearchScope) {
        scope = next
        if let shown { search(SearchEntry(query: shown.query, scope: next)) }
    }

    func retryMembers() {
        if let shown { findMembers(shown) }
    }

    /// 从结果回到打字、看搜索历史，框里的字留着
    func backToTyping() {
        shown = nil
        posts.restart()
        finding?.cancel()
        membersLoading = false
    }

    func removeHistory(_ entry: SearchEntry) {
        forum.searchHistory.remove(entry)
    }

    func clearHistory() {
        forum.searchHistory.clear()
        editingHistory = false
    }

    private func search(_ entry: SearchEntry) {
        forum.searchHistory.add(entry)
        editingHistory = false
        shown = entry
        switch entry.scope {
        case .posts: posts.restart()
        case .users: findMembers(entry)
        }
    }

    private func findMembers(_ entry: SearchEntry) {
        finding?.cancel()
        members = nil
        membersError = nil
        membersLoading = true
        finding = Task {
            do {
                members = try await forum.members.find(entry.query)
            } catch is CancellationError {
                return
            } catch {
                membersError = error.userMessage
            }
            membersLoading = false
        }
    }
}

/// 左滑屏蔽一个帖子：记进屏蔽的帖子，列表里就不再显示，提示一声、能撤销。首页列表和搜索结果都用它
func blockPost(_ post: PostSummary, in blockedPosts: BlockedPosts, toasts: ToastState) {
    blockedPosts.block(post)
    toasts.show(.done("已屏蔽这个帖子") { blockedPosts.unblock(post.id) })
}
