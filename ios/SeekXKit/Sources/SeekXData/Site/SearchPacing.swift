@_spi(SiteAccess) import SeekXCore
import Foundation

/// 站点的找人和搜帖子共用一个限速：一次只搜一个，上一次的回复到了以后等够 `NodeSeek.searchInterval` 再发下一次，站点收到的两次之间一定隔够
final class SearchPacing {
    private let turns = TurnLock()
    private var lastDoneAt: ContinuousClock.Instant?

    func search<T>(_ body: () async throws -> T) async throws -> T {
        await turns.lock()
        defer {
            lastDoneAt = .now
            turns.unlock()
        }
        if let lastDoneAt {
            try await Task.sleep(until: lastDoneAt + NodeSeek.searchInterval, clock: .continuous)
        }
        return try await body()
    }
}

/// 一次只让一个进去，后来的按先后排队等
final class TurnLock {
    private var busy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func lock() async {
        guard busy else {
            busy = true
            return
        }
        await withCheckedContinuation { waiting.append($0) }
    }

    func unlock() {
        if waiting.isEmpty {
            busy = false
        } else {
            waiting.removeFirst().resume()
        }
    }
}
