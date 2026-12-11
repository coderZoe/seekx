import Foundation

/// 缓动曲线：和 CSS、Core Animation 的三次贝塞尔一样，由两个控制点 (x1, y1)、(x2, y2) 定一条从 (0, 0) 到 (1, 1) 的曲线。
/// 自己按时间画的动画（转圈、骨架闪动、下拉刷新的圆弧、轮播、楼层闪一下）用它把时间的进度换成动画的进度
public struct TimingCurve: Sendable {
    private let x1: Double
    private let y1: Double
    private let x2: Double
    private let y2: Double

    public init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        self.x1 = x1
        self.y1 = y1
        self.x2 = x2
        self.y2 = y2
    }

    /// 开头快、结尾慢慢停住，和系统的 easeOut 一样
    public static let easeOut = TimingCurve(0, 0, 0.58, 1)

    /// 时间的进度是 progress（0 到 1）时曲线的值
    public func value(at progress: Double) -> Double {
        sample(y1, y2, at: parameter(for: min(max(progress, 0), 1)))
    }

    /// 曲线上横坐标是 x 的那一点对应的参数：先用牛顿法逼近，收不拢时改用二分
    private func parameter(for x: Double) -> Double {
        var t = x
        for _ in 0..<8 {
            let error = sample(x1, x2, at: t) - x
            if abs(error) < precision { return t }
            let slope = derivative(x1, x2, at: t)
            if abs(slope) < precision { break }
            t -= error / slope
        }
        var low = 0.0
        var high = 1.0
        t = x
        while high - low > precision {
            if sample(x1, x2, at: t) < x { low = t } else { high = t }
            t = (low + high) / 2
        }
        return t
    }

    /// 一个坐标轴上的三次贝塞尔：两头是 0 和 1，中间两个控制点是 a、b
    private func sample(_ a: Double, _ b: Double, at t: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
    }

    private func derivative(_ a: Double, _ b: Double, at t: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * a + 6 * u * t * (b - a) + 3 * t * t * (1 - b)
    }
}

/// 算到多准就停：远小于一个像素在一次动画里占的比例
private let precision = 1e-6
