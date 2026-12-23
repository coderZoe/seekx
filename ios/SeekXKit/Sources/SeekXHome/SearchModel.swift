import Combine
import Foundation
import SeekXCore
import SeekXData
import SeekXUI

/// 首页搜索：框里的字和搜什么、正在看哪次搜索的结果（帖子或人）、搜索历史在不在删除状态。和搜索层一起建、一起去掉
final class SearchModel: ObservableObject {
    @Published private(set) var input = ""
    @Published private(set) var scope = SearchScope.posts(category: nil)

    /// 正在看结果的那次搜索，nil 是在打字、看搜索历史
    @Published private(set) var shown: SearchEntry?

    /// 搜索历史在删除状态：每条带 ×，点条目不搜
    @Published var editingHistory = false

    private(set) var posts: PagedList<PostSummary, Int>!

    /// 找到的人，nil 是还没找过
    @Published private(set) var members: [MemberSummary]?
    @Published private(set) var membersError: String?
    @Published private(set) var membersLoading = false

    private let forum: Forum
    private var finding: Task<Void, Never>?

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
        finding = Task { [weak self, forum] in
            do {
                let found = try await forum.members.find(entry.query)
                guard !Task.isCancelled else { return }
                self?.members = found
            } catch {
                guard !Task.isCancelled else { return }
                self?.membersError = error.userMessage
            }
            self?.membersLoading = false
        }
    }
}
