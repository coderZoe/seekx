import Foundation

/// 站点请求的名额：每秒恢复 `paceRate` 个，最多攒 `paceBurst` 个，每个请求发出前领一个；用户在等的可以用光，提前取的和定时查的要留下 `paceReserve` 个；
/// 不够时按 `SiteWork.Kind` 先后、同一类里按事轮流排队；被站点拒绝时（`refused`）名额清零、速度减半，之后每 `paceRecover` 没再被拒加回 `paceRecoverStep`
actor RequestPacer {
    /// 一个排着队的请求：轮到时继续，等着时被取消就带着取消离开
    private struct Turn {
        let id: UUID
        let continuation: CheckedContinuation<Void, Error>
    }

    private let clock = ContinuousClock()
    private var tokens = paceBurst
    private var rate = paceRate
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

    /// 现在每秒恢复几个名额，被拒后会变小
    var currentRate: Double {
        refill()
        return rate
    }

    /// 替 work 领一个名额，轮到之前一直等着；等着时任务被取消就抛出取消
    func acquire(_ work: SiteWork) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            // 排进队和取消都在这个 actor 上做：取消要等这里挂起，那时已经排进队了
            try await withCheckedThrowingContinuation { continuation in
                enqueue(Turn(id: id, continuation: continuation), for: work)
                dispatch()
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
    }

    /// 站点嫌太快拒绝了一个请求：名额清零，速度减半
    func refused() {
        refill()
        tokens = 0
        rate = max(paceMinRate, rate / 2)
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

    /// 名额够的就放行；还有排着的就定好名额够时再来
    private func dispatch() {
        refill()
        while let kind = firstWaitingKind(), tokens >= needed(kind) {
            tokens -= 1
            takeNext(kind).continuation.resume()
        }
        scheduleWakeUp()
    }

    /// 轮到的那件事的第一个请求。这件事还有排着的，就排到这一类的最后
    private func takeNext(_ kind: SiteWork.Kind) -> Turn {
        var groups = queues[kind, default: []]
        var group = groups.removeFirst()
        let turn = group.turns.removeFirst()
        if !group.turns.isEmpty { groups.append(group) }
        queues[kind] = groups
        return turn
    }

    private func firstWaitingKind() -> SiteWork.Kind? {
        SiteWork.Kind.allCases.first { !(queues[$0]?.isEmpty ?? true) }
    }

    /// 这一类领一个名额时手边至少要有几个：用户在等的有一个就行，别的要留下 `paceReserve` 个
    private func needed(_ kind: SiteWork.Kind) -> Double {
        kind == .interactive ? 1 : 1 + paceReserve
    }

    private func scheduleWakeUp() {
        wakeUp?.cancel()
        guard let kind = firstWaitingKind() else { return }
        let wait = Duration.seconds(max((needed(kind) - tokens) / rate, 0.001))
        wakeUp = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled else { return }
            await self?.dispatch()
        }
    }

    /// 按过去的时间恢复名额；被拒后满 `paceRecover` 没再被拒的，每满一次加速一档
    private func refill() {
        let now = clock.now
        tokens = min(paceBurst, tokens + (now - refilledAt).seconds * rate)
        refilledAt = now
        while rate < paceRate, now - calmSince >= paceRecover {
            rate = min(paceRate, rate + paceRecoverStep)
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
