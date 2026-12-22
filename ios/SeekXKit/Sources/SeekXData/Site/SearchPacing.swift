@_spi(SiteAccess) import SeekXCore
import Foundation

/// 站点的找人和搜帖子共用一个限速：一次只搜一个，上一次的回复到了以后等够 `NodeSeek.searchInterval` 再发下一次，站点收到的两次之间一定隔够
final class SearchPacing {
    private let turns = AsyncLock()
    private var lastDoneAt: ContinuousClock.Instant?

    func search<T>(_ body: () async throws -> T) async throws -> T {
        await turns.lock()
        defer { turns.unlock() }
        if let lastDoneAt {
            try await Task.sleep(until: lastDoneAt + NodeSeek.searchInterval, clock: .continuous)
        }
        // 等着时取消了的没有发出去，不算一次
        defer { lastDoneAt = .now }
        return try await body()
    }
}
