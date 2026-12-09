import Foundation
import Observation
import SeekXCore
import SeekXData

/// 一个用户的信息现在知道到哪一步
enum MemberLookup: Equatable {
    /// 还在取，一次都还没取到
    case waiting
    case found(Member)
    /// 按名字没有找到这个人
    case notFound
    /// 一次都没取到，带着给用户看的原因
    case failed(String)

    /// 取到的信息，还没取到、没取到或没有这个人时为 nil
    var member: Member? {
        if case .found(let member) = self { member } else { nil }
    }
}

/// 一个用户的信息和关注操作，卡片和主页共用：uid 为 nil 时先按名字找人，name 为 nil 时只知道 uid；
/// 已经有信息时再取失败、关注失败的原因交给 onFailure
@Observable
final class MemberState {
    private(set) var uid: Int?
    let name: String?
    private(set) var lookup = MemberLookup.waiting

    /// 正在取用户信息，下拉刷新时也是
    private(set) var loading = false

    /// 正在等站点回应关注或取消关注
    private(set) var following = false

    @ObservationIgnored private let members: Members
    @ObservationIgnored private let onFailure: (String) -> Void
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var round = 0

    init(members: Members, uid: Int?, name: String?, onFailure: @escaping (String) -> Void) {
        self.members = members
        self.uid = uid
        self.name = name
        self.onFailure = onFailure
    }

    isolated deinit {
        loadTask?.cancel()
    }

    var member: Member? { lookup.member }

    /// 取用户信息，返回这一次取的任务，下拉刷新等它做完；又开始了新的一次时，这一次的结果不算数
    @discardableResult
    func load() -> Task<Void, Never> {
        loadTask?.cancel()
        round += 1
        let current = round
        if member == nil { lookup = .waiting }
        loading = true
        let task = Task { [weak self, members, uid, name] in
            let result: Result<MemberLookup, Error>
            do {
                let id: Int? = if let uid { uid } else if let name { try await members.uidOf(name) } else { nil }
                if let id {
                    result = .success(.found(try await members.load(id)))
                } else {
                    result = .success(.notFound)
                }
            } catch {
                result = .failure(error)
            }
            self?.receive(result, round: current)
        }
        loadTask = task
        return task
    }

    private func receive(_ result: Result<MemberLookup, Error>, round current: Int) {
        guard current == round else { return }
        loading = false
        switch result {
        case .success(let found):
            if let member = found.member { uid = member.uid }
            lookup = found
        case .failure(let error):
            guard !(error is CancellationError) else { return }
            if member == nil { lookup = .failed(error.userMessage) } else { onFailure(error.userMessage) }
        }
    }

    /// 关注或取消关注，成功后粉丝数跟着变；是用户自己点的，页面关掉时已经发出的照样做完
    func toggleFollow() {
        guard let current = member, !following else { return }
        following = true
        Task { [weak self, members] in
            do {
                try await members.setFollowed(current.uid, !current.followed)
                self?.lookup = .found(current.withFollowed(!current.followed))
            } catch {
                if !(error is CancellationError) { self?.onFailure(error.userMessage) }
            }
            self?.following = false
        }
    }
}
