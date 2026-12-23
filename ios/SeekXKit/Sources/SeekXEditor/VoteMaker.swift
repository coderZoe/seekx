import Combine
import SeekXCore
import SeekXData
import SwiftUI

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
