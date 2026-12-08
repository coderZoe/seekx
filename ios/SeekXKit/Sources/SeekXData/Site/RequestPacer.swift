import Foundation

/// 站点请求的名额，分两份：所有请求共用的一份照站点自己的限速，每秒恢复 `paceRate` 个、最多攒 `paceBurst` 个；
/// 打开页面（HTML）另有一份照 Cloudflare 对连续打开页面的限制，每秒恢复 `pagePaceRate` 个、最多攒 `pagePaceBurst` 个。
/// 每个请求发出前领一个，打开页面的两份各领一个；用户在等的可以用光，提前取的和定时查的每份都要留下 `paceReserve` 个。
/// 不够时按 `SiteWork.Kind` 先后、同一类里按事轮流排队，排着的页面在等页面那份时，不打开页面的照样先发；
/// 被站点拒绝时（`refused`）共用的那份清零、速度减半，之后每 `paceRecover` 没再被拒加回 `paceRecoverStep`
actor RequestPacer {
    /// 一个排着队的请求：轮到时继续，等着时被取消就带着取消离开；page 表示打开页面
    private struct Turn {
        let id: UUID
        let page: Bool
        let continuation: CheckedContinuation<Void, Error>
    }

    /// 一份名额：攒着几个，每秒恢复几个，最多攒几个
    private struct Bucket {
        var tokens: Double
        var rate: Double
        let burst: Double

        init(rate: Double, burst: Double) {
            tokens = burst
            self.rate = rate
            self.burst = burst
        }

        mutating func refill(after seconds: Double) {
            tokens = min(burst, tokens + seconds * rate)
        }

        /// 攒到 needed 个还要等几秒，已经够了为 0
        func wait(for needed: Double) -> Double {
            max((needed - tokens) / rate, 0)
        }
    }

    private let clock = ContinuousClock()
    private var site = Bucket(rate: paceRate, burst: paceBurst)
    private var pages = Bucket(rate: pagePaceRate, burst: pagePaceBurst)
    private var refilledAt: ContinuousClock.Instant
    /// 上次被拒或者加速的时候，从这时起满 `paceRecover` 没再被拒就加速一档
    private var calmSince: ContinuousClock.Instant
    /// 排着队的请求：每一类里按事分组，组按轮到的先后排
    private var queues: [SiteWork.Kind: [(name: String, turns: [Turn])]] = [:]
    private var wakeUp: Task<Void, Never>?

    init() {
        refilledAt = clock.now
        calmSince = refilledAt
    }

    /// 现在共用的那份每秒恢复几个，被拒后会变小
    var currentRate: Double {
        refill()
        return site.rate
    }

    /// 替 work 领名额，page 为 true 时是打开页面、两份各领一个；轮到之前一直等着，等着时任务被取消就抛出取消
    func acquire(_ work: SiteWork, page: Bool) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            // 排进队和取消都在这个 actor 上做：取消要等这里挂起，那时已经排进队了
            try await withCheckedThrowingContinuation { continuation in
                enqueue(Turn(id: id, page: page, continuation: continuation), for: work)
                dispatch()
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
    }

    /// 站点嫌太快拒绝了一个请求：共用的那份清零，速度减半
    func refused() {
        refill()
        site.tokens = 0
        site.rate = max(paceMinRate, site.rate / 2)
        calmSince = clock.now
        dispatch()
    }

    private func enqueue(_ turn: Turn, for work: SiteWork) {
        var groups = queues[work.kind, default: []]
        if let index = groups.firstIndex(where: { $0.name == work.name }) {
            groups[index].turns.append(turn)
        } else {
            groups.append((work.name, [turn]))
        }
        queues[work.kind] = groups
    }

    private func cancel(_ id: UUID) {
        for kind in SiteWork.Kind.allCases {
            guard var groups = queues[kind] else { continue }
            for index in groups.indices {
                if let position = groups[index].turns.firstIndex(where: { $0.id == id }) {
                    let turn = groups[index].turns.remove(at: position)
                    if groups[index].turns.isEmpty { groups.remove(at: index) }
                    queues[kind] = groups
                    turn.continuation.resume(throwing: CancellationError())
                    dispatch()
                    return
                }
            }
        }
        // 已经轮到了：请求照常发，发的时候自己会看到取消
    }

    /// 名额够的就放行；还有排着的就定好最早能放行的时候再来
    private func dispatch() {
        refill()
        while let ready = nextReady() {
            let turn = take(ready.kind, group: ready.group, turn: ready.turn)
            site.tokens -= 1
            if turn.page { pages.tokens -= 1 }
            turn.continuation.resume()
        }
        scheduleWakeUp()
    }

    /// 现在就能放行的那一个：按类的先后，同一类里按事轮流，一件事里按排进来的先后，跳过还在等页面那份的
    private func nextReady() -> (kind: SiteWork.Kind, group: Int, turn: Int)? {
        for kind in SiteWork.Kind.allCases {
            for (group, waiting) in (queues[kind] ?? []).enumerated() {
                if let turn = waiting.turns.firstIndex(where: { wait(for: $0, kind) == 0 }) { return (kind, group, turn) }
            }
        }
        return nil
    }

    /// 这一类的这个请求还要等几秒名额才够，够了为 0
    private func wait(for turn: Turn, _ kind: SiteWork.Kind) -> Double {
        let needed = needed(kind)
        return max(site.wait(for: needed), turn.page ? pages.wait(for: needed) : 0)
    }

    /// 取出第 group 件事里的第 turn 个请求。这件事还有排着的，就排到这一类的最后
    private func take(_ kind: SiteWork.Kind, group: Int, turn: Int) -> Turn {
        var groups = queues[kind, default: []]
        var waiting = groups.remove(at: group)
        let taken = waiting.turns.remove(at: turn)
        if !waiting.turns.isEmpty { groups.append(waiting) }
        queues[kind] = groups
        return taken
    }

    /// 这一类领名额时每份手边至少要有几个：用户在等的有一个就行，别的要留下 `paceReserve` 个
    private func needed(_ kind: SiteWork.Kind) -> Double {
        kind == .interactive ? 1 : 1 + paceReserve
    }

    private func scheduleWakeUp() {
        wakeUp?.cancel()
        let waits = SiteWork.Kind.allCases.flatMap { kind in (queues[kind] ?? []).flatMap { $0.turns.map { wait(for: $0, kind) } } }
        guard let soonest = waits.min() else { return }
        wakeUp = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(soonest, 0.001)))
            guard !Task.isCancelled else { return }
            await self?.dispatch()
        }
    }

    /// 按过去的时间恢复两份名额；共用的那份被拒后满 `paceRecover` 没再被拒的，每满一次加速一档
    private func refill() {
        let now = clock.now
        let seconds = (now - refilledAt).seconds
        site.refill(after: seconds)
        pages.refill(after: seconds)
        refilledAt = now
        while site.rate < paceRate, now - calmSince >= paceRecover {
            site.rate = min(paceRate, site.rate + paceRecoverStep)
            calmSince += paceRecover
        }
    }
}

nonisolated extension Duration {
    /// 换成秒数
    var seconds: Double {
        let (seconds, attoseconds) = components
        return Double(seconds) + Double(attoseconds) / 1e18
    }
}
