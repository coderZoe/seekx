import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 跳到一层后那一层闪一下：先亮着停一会儿，再慢慢淡掉
private let flashHold: Double = 0.4
private let flashFade: Double = 1

/// 跳到一层楼后让它闪一下：floor 是正在闪的那一层，startedAt 是开始的时候；亮度只看过了多久（`level(at:)`），
/// 闪的途中才建出来的行（跳过去时才排出来的楼层）也按当时的亮度画。闪完 floor 变回 nil
final class FloorFlash: ObservableObject {
    @Published private(set) var floor: Int?
    @Published private(set) var startedAt = Date.distantPast

    func play(_ floor: Int) {
        let now = Date.now
        self.floor = floor
        startedAt = now
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(flashHold + flashFade))
            if let self, startedAt == now { self.floor = nil }
        }
    }

    /// date 时的亮度：先亮着停 `flashHold` 秒，再用 `flashFade` 秒淡掉
    func level(at date: Date) -> Double {
        let fading = (date.timeIntervalSince(startedAt) - flashHold) / flashFade
        if fading <= 0 { return 1 }
        return fading >= 1 ? 0 : 1 - TimingCurve.easeOut.value(at: fading)
    }
}
