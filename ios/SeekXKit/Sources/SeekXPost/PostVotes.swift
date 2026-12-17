import Combine
import SeekXCore
import SeekXData
import SeekXUI

/// 一个投票的显示状态：selection 是还没提交的选择
struct VoteState {
    var info: VoteInfo?
    var error: String?
    var selection: Set<Int> = []
    var submitting = false
}

/// 帖子里的投票：第一次显示时取内容，选好后确认一次再提交，提交后显示结果
final class PostVotes: ObservableObject {
    @Published private var states: [Int: VoteState] = [:]
    /// 在问要不要提交的那个投票
    @Published private(set) var confirming: Int?

    private let votes: Votes
    private let actions: Work
    private var loading: Set<Int> = []

    init(votes: Votes, actions: Work) {
        self.votes = votes
        self.actions = actions
    }

    func state(_ id: Int) -> VoteState {
        states[id] ?? VoteState()
    }

    /// 显示时调用，取到过或者正在取时不再取
    func load(_ id: Int) {
        guard states[id]?.info == nil, !loading.contains(id) else { return }
        loading.insert(id)
        states[id, default: VoteState()].error = nil
        Task { [weak self, votes] in
            let result: Result<VoteInfo, Error>
            do {
                result = .success(try await votes.load(id))
            } catch {
                result = .failure(error)
            }
            self?.loaded(id, result)
        }
    }

    /// 单选时换成这一项，多选时勾上或去掉
    func choose(_ id: Int, option: Int) {
        var state = state(id)
        if state.info?.multiple == true {
            if state.selection.contains(option) { state.selection.remove(option) } else { state.selection.insert(option) }
        } else {
            state.selection = [option]
        }
        states[id] = state
    }

    /// 点了"提交投票"：先问一次，提交后不能改
    func ask(_ id: Int) {
        confirming = id
    }

    func cancel() {
        confirming = nil
    }

    /// 确认了提交：站点收下了就是投上了，丢掉投票前的内容重新取结果；没收下时什么都不变
    func submit(_ id: Int) {
        confirming = nil
        let selection = state(id).selection
        guard !selection.isEmpty, !state(id).submitting else { return }
        states[id, default: VoteState()].submitting = true
        actions.launch { [weak self, votes] in
            do {
                try await votes.cast(id, optionIds: Array(selection))
            } catch {
                self?.states[id]?.submitting = false
                throw error
            }
            self?.states[id] = VoteState()
            self?.load(id)
        }
    }

    private func loaded(_ id: Int, _ result: Result<VoteInfo, Error>) {
        loading.remove(id)
        switch result {
        case .success(let info): states[id, default: VoteState()].info = info
        case .failure(let error) where !(error is CancellationError): states[id, default: VoteState()].error = error.userMessage
        case .failure: break
        }
    }
}
