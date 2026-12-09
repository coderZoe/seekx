@_spi(SiteAccess) import SeekXCore
import Observation

/// 一处界面要显示等级的人，各自按从上到下排：onScreen 在屏幕上，用户正看着；ahead 在下面快要看到，不和 onScreen 重复
public struct LevelRange: Equatable, Sendable {
    public let onScreen: [Int]
    public let ahead: [Int]

    public init(onScreen: [Int], ahead: [Int]) {
        self.onScreen = onScreen
        self.ahead = ahead
    }
}

/// 用户的等级，照 NodeSeek X 的等级标签：按 uid 一个个查用户信息，记在内存里，最多 `maxLevelsKept` 个人，查到超过 `levelFreshTime` 的再看到时先给旧的、
/// 在后台重查；屏幕上的算用户在等的请求，快要看到的算提前取的
@Observable
public final class MemberLevels {
    /// 查到的等级，uid 对应等级，查到或者变了时更新
    public private(set) var known: [Int: Int] = [:]

    @ObservationIgnored private let site: SiteClient

    /// 每个人的等级是什么时候查到的
    @ObservationIgnored private var checkedAt: [Int: ContinuousClock.Instant] = [:]

    /// 每个人最近一次被看到是第几次（`seen` 每看到一次加一），满了先丢数最小、最久没看到的
    @ObservationIgnored private var lastSeen: [Int: Int] = [:]
    @ObservationIgnored private var seen = 0

    /// 现在有几处要这个人的等级：界面上显示的范围，或者等着楼主等级的风险提醒
    @ObservationIgnored private var wanted: [Int: Int] = [:]

    /// 正在查的人
    @ObservationIgnored private var asking: [Int: Lookup] = [:]

    /// 正在查一个人：task 是这次的请求，按 work 那一类排队；改成更急的一类时换一个请求，等着的照样拿到结果
    private final class Lookup {
        var work: SiteWork
        var task: Task<Void, Never>?
        var waiters: [CheckedContinuation<Int?, Never>] = []

        init(work: SiteWork) {
            self.work = work
        }
    }

    private let onScreenWork = SiteWork.interactive("等级")
    private let aheadWork = SiteWork.prefetch("等级")

    init(site: SiteClient) {
        self.site = site
    }

    /// 一处界面要显示这些人的等级，范围变了就发来新的一组：没查过或查到太久的去查，不在新一组里的不要了，到了屏幕上的改按用户在等的排；
    /// 一直等着 ranges，所在的任务取消或者 ranges 结束时，这一处要的都撤回
    public func show(_ ranges: AsyncStream<LevelRange>) async {
        var shown: Set<Int> = []
        for await range in ranges {
            let next = Set(range.onScreen + range.ahead)
            let entering = next.subtracting(shown)
            entering.forEach(want)
            shown.subtracting(next).forEach(release)
            shown = next
            for uid in range.onScreen where (entering.contains(uid) && stale(uid)) || asking[uid] != nil {
                _ = ask(uid, onScreenWork)
            }
            for uid in range.ahead where entering.contains(uid) && stale(uid) {
                _ = ask(uid, aheadWork)
            }
        }
        shown.forEach(release)
    }

    /// 不管记着的有没有过期，现在就查一次，算调用方那一类请求，界面上正在查这个人时等那一份；查不到时为 nil
    public func fresh(_ uid: Int) async -> Int? {
        want(uid)
        let lookup = ask(uid, SiteWork.current)
        let level = await withCheckedContinuation { lookup.waiters.append($0) }
        release(uid)
        return level
    }

    /// 别处取到了这个人现在的等级
    func record(_ uid: Int, _ level: Int) {
        checkedAt[uid] = .now
        touch(uid)
        if known[uid] != level { known[uid] = level }
        while checkedAt.count > maxLevelsKept, let oldest = lastSeen.min(by: { $0.value < $1.value })?.key {
            checkedAt[oldest] = nil
            lastSeen[oldest] = nil
            known[oldest] = nil
        }
    }

    private func want(_ uid: Int) {
        wanted[uid, default: 0] += 1
        touch(uid)
    }

    /// 少一处要这个人的等级，没人要了就撤回还没查完的
    private func release(_ uid: Int) {
        let left = (wanted[uid] ?? 1) - 1
        if left > 0 {
            wanted[uid] = left
            return
        }
        wanted[uid] = nil
        guard let lookup = asking.removeValue(forKey: uid) else { return }
        lookup.task?.cancel()
        answer(lookup, nil)
    }

    /// 没查过，或者查到太久了
    private func stale(_ uid: Int) -> Bool {
        guard let at = checkedAt[uid] else { return true }
        return ContinuousClock.now - at >= levelFreshTime
    }

    private func touch(_ uid: Int) {
        seen += 1
        lastSeen[uid] = seen
    }

    /// 按 work 那一类查这个人的等级：正在查的就用那一份，那一份排在不如 work 急的类里时撤回、重新按 work 排
    private func ask(_ uid: Int, _ work: SiteWork) -> Lookup {
        if let current = asking[uid], current.work.kind.rawValue <= work.kind.rawValue { return current }
        let lookup = asking[uid] ?? Lookup(work: work)
        lookup.task?.cancel()
        lookup.work = work
        lookup.task = Task { [weak self, site] in
            let level = await SiteWork.run(work) { await Self.lookUp(uid, site: site) }
            guard !Task.isCancelled else { return }
            self?.finish(uid, lookup, level)
        }
        asking[uid] = lookup
        return lookup
    }

    private func finish(_ uid: Int, _ lookup: Lookup, _ level: Int?) {
        if let level { record(uid, level) }
        if asking[uid] === lookup { asking[uid] = nil }
        answer(lookup, level)
    }

    private func answer(_ lookup: Lookup, _ level: Int?) {
        let waiters = lookup.waiters
        lookup.waiters = []
        waiters.forEach { $0.resume(returning: level) }
    }

    private static func lookUp(_ uid: Int, site: SiteClient) async -> Int? {
        do {
            return try await site.read(NodeSeek.memberLevelUrl(uid)) { try NodeSeek.parseMemberLevel($0) }
        } catch {
            if !(error is CancellationError) { Diagnostics.failed("查等级", error) }
            return nil
        }
    }
}
