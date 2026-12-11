import SwiftUI
import UIKit

/// 拉过头的阻力系数：UIKit 滚动视图拉过头时用的 0.55
private let rubberBandFactor: CGFloat = 0.55

/// 松手后滑到位的弹簧快慢：约 0.3 秒，和原来左滑合上、滑出去的快慢一样
private let settleResponse: CGFloat = 0.3

/// 离终点不到半个点就算滑到了：屏幕上已经看不出差别
private let reachTolerance: CGFloat = 0.5

/// 拖动用的几种算法，都照 UIKit 的滚动和苹果 WWDC 2018 "Designing Fluid Interfaces" 里的做法：
/// 拖过头时越拉越拉不动；松手时按速度算出照系统的减速会滑到哪，据此定停在哪；再带着松手的速度用弹簧滑过去
enum DragSettle {
    /// 拖过头 overshoot 时内容实际走多远：和 UIKit 滚动视图拉过头一样，越拉越拉不动，怎么拉也到不了 dimension
    static func resisted(_ overshoot: CGFloat, dimension: CGFloat) -> CGFloat {
        guard dimension > 0 else { return 0 }
        let pulled = (1 - 1 / (abs(overshoot) * rubberBandFactor / dimension + 1)) * dimension
        return overshoot < 0 ? -pulled : pulled
    }

    /// 在 position 以 velocity（点每秒）松手，照系统的减速会滑到哪
    static func projected(_ position: CGFloat, velocity: CGFloat) -> CGFloat {
        let rate = UIScrollView.DecelerationRate.normal.rawValue
        return position + velocity / 1000 * rate / (1 - rate)
    }

    /// 从 from 滑到 to、松手时速度是 velocity（点每秒，和 to - from 同向为正）的弹簧：不回弹，快慢和系统的滚动停靠差不多
    static func spring(from: CGFloat, to: CGFloat, velocity: CGFloat) -> Animation {
        let distance = to - from
        // SwiftUI 的弹簧初速度按"每秒走完整段距离的几倍"算
        let relative = abs(distance) < 0.5 ? 0 : velocity / distance
        let stiffness = pow(2 * .pi / settleResponse, 2)
        let damping = 4 * .pi / settleResponse
        return .interpolatingSpring(mass: 1, stiffness: stiffness, damping: damping, initialVelocity: relative)
    }
}

extension View {
    /// value 走到 end（离它不到半个点，看起来已经到了）或越过 end 时调一次 action，退回去再走到时再调：拖着时直接设的、动画一帧帧插出来的都算。
    /// 弹簧越到最后走得越慢，等它分毫不差地落到 end 要多等好一会儿，看起来到了就算到（iOS 16 的 withAnimation 没有播完的回调）
    func onReach(_ end: CGFloat, of value: CGFloat, perform action: @escaping () -> Void) -> some View {
        modifier(ReachWatcher(value: value, end: end, action: action))
    }
}

/// 跟着动画一帧帧拿到 value 的插值，量它到没到 end
private struct ReachWatcher: ViewModifier, Animatable {
    var value: CGFloat
    let end: CGFloat
    let action: () -> Void

    var animatableData: CGFloat {
        get { value }
        set { value = newValue }
    }

    func body(content: Content) -> some View {
        let reached = end > 0 && value >= end - reachTolerance
        return content.task(id: reached) {
            if reached { action() }
        }
    }
}
