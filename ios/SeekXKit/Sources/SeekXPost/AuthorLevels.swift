import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 替楼层列表查作者的等级：列表滚动时把屏幕上和快看到的作者交过来（`report`），变了才交给 `source`；
/// 滑动中范围稳定 `levelSettleTime` 才交，快速划过的楼层不查
final class LevelLookup {
    /// 查等级的那一处，不用查时为 nil
    private(set) var source: MemberLevels?
    private var ranges: AsyncStream<LevelRange>.Continuation?
    private var showing: Task<Void, Never>?
    /// 上次要交出去的范围
    private var latest: LevelRange?
    /// 滑动中等范围稳定了再交出去的那一次
    private var settling: Task<Void, Never>?

    deinit {
        ranges?.finish()
        showing?.cancel()
        settling?.cancel()
    }

    /// 换上要不要查等级：从无到有时开始交范围，从有到无时停下
    func use(_ next: MemberLevels?) {
        guard next !== source else { return }
        ranges?.finish()
        showing?.cancel()
        settling?.cancel()
        ranges = nil
        showing = nil
        latest = nil
        source = next
        guard let next else { return }
        let (stream, continuation) = AsyncStream<LevelRange>.makeStream()
        ranges = continuation
        showing = Task { await next.show(stream) }
    }

    func report(_ range: LevelRange, scrolling: Bool) {
        guard let ranges, range != latest else { return }
        latest = range
        settling?.cancel()
        if scrolling {
            settling = Task { [weak self] in
                try? await Task.sleep(for: levelSettleTime)
                guard !Task.isCancelled else { return }
                self?.ranges?.yield(range)
            }
        } else {
            ranges.yield(range)
        }
    }
}

/// 盯着查到的用户等级，把 uid 的等级交给 content，还没查到时是 nil：等级查到了，这一层的头部跟着换上
struct KnownLevel<Content: View>: View {
    @ObservedObject var levels: MemberLevels
    let uid: Int?
    @ViewBuilder let content: (Int?) -> Content

    var body: some View {
        content(uid.flatMap { levels.known[$0] })
    }
}
