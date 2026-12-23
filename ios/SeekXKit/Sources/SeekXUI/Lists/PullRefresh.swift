import Combine
import SwiftUI

/// 拉多远开始刷新，也是刷新时内容停在多低：正好露出放圆弧的那一块
let pullThreshold: CGFloat = 64
private let arcSize: CGFloat = 24

/// 拉够了时圆弧画到一圈的几成：差一小截没合上，再往下拉也不会合上
private let fullPullArc = 0.9

/// 从没拉到拉够，圆弧跟着手转过多少度，看得出在动
private let pullTurn = 180.0

/// 刷新完圆弧长成一整圈用多久：从最短的一成圈长满用 0.3 秒，缺口小的按比例缩短
private let closeDuration = 0.3

/// 圆弧长成一整圈时先快后慢
private let closeCurve = TimingCurve(0.4, 0, 0.2, 1)

/// 内容停在下面、收回去的快慢
let pullSettle = Animation.spring(response: 0.3, dampingFraction: 1)

/// 下拉刷新走到了哪一步
private enum PullStage {
    /// 没在刷新：显示跟手拉出来的圆弧
    case off
    /// 刷新中：从 since 起转圈
    case spinning(since: Date)
    /// 刷新完了，圆弧从 at 时的长度 from 起正长成一整圈：合上之前内容不收回去
    case closing(since: Date, at: Date, from: Double)
    /// 合上了：内容收回去，整圈跟着缩小，完全收回去后回到 off
    case closed
}

/// 下拉刷新：内容往下拉出了多远、走到了哪一步。和系统的下拉刷新一样，拉够了就开始刷新，不用等松手；
/// 刷新时和刚刷新完内容停在圆弧下面（`hold`），刷新完圆弧长成一整圈、合上，内容再收回去。
/// SwiftUI 的滚动视图（`RefreshScroll`）和 UIKit 的列表都用它，圆弧由 `RefreshIndicator` 画
@MainActor
public final class PullRefresh: ObservableObject {
    /// 内容往下拉出了多远
    let distance = PullDistance()
    @Published fileprivate private(set) var stage = PullStage.off
    /// 内容该停在下面多高变了时调：UIKit 的列表靠它改内容边距
    public var onHoldChange: ((CGFloat) -> Void)?

    public init() {}

    /// 刷新时和刚刷新完内容停在下面多高，别的时候是 0
    public var hold: CGFloat { holding ? pullThreshold : 0 }

    var holding: Bool {
        switch stage {
        case .spinning, .closing: true
        case .off, .closed: false
        }
    }

    /// 内容现在往下拉出了 distance：拉够了就用 refresh 刷新，refresh 为 nil 时只是回弹；合上后内容收回到顶，回到没在刷新
    public func pull(_ offset: CGFloat, refresh: (() async -> Void)?) {
        let pulled = max(offset, 0)
        if distance.value != pulled { distance.value = pulled }
        switch stage {
        case .off where pulled >= pullThreshold: if let refresh { start(refresh) }
        case .closed where pulled == 0: stage = .off
        default: break
        }
    }

    private func start(_ refresh: @escaping () async -> Void) {
        let since = Date.now
        withAnimation(pullSettle) { stage = .spinning(since: since) }
        onHoldChange?(hold)
        Task {
            await refresh()
            let now = Date.now
            let from = Spin.sweep(now.timeIntervalSince(since))
            stage = .closing(since: since, at: now, from: from)
            try? await Task.sleep(for: .seconds(closeDuration * (1 - from) / (1 - Spin.shortest)))
            withAnimation(pullSettle) { stage = .closed }
            onHoldChange?(hold)
        }
    }
}

/// 内容往下拉出了多远：拉的时候每一帧都变，和刷新走到哪一步分开放，只有圆弧跟着它重画，列表不跟着。
/// 列表每滚一帧都交来一次，没在下拉时都是 0，只在变了时才改：@Published 每次赋值都让圆弧重画，连带整页重新排版
@MainActor
final class PullDistance: ObservableObject {
    @Published fileprivate(set) var value: CGFloat = 0
}

/// 下拉刷新的圆弧：跟手拉出来的从正上方顺时针一点点画出来并跟着手转，刷新时转圈，刷新完长成一整圈；
/// 没拉也没在刷新时什么都不画（不留一个缩到 0 的视图：它的位置算出来是无穷大，读屏还会留下一个空节点）。top 是内容最上面被别的东西压住多高，color 是圆弧的颜色
public struct RefreshIndicator: View {
    @ObservedObject private var state: PullRefresh
    @ObservedObject private var distance: PullDistance
    private let top: CGFloat
    private let color: ThemeColor

    public init(_ state: PullRefresh, top: CGFloat = 0, color: ThemeColor = Theme.primary) {
        self.state = state
        distance = state.distance
        self.top = top
        self.color = color
    }

    public var body: some View {
        if distance.value > 0 || state.holding {
            let opened = min(distance.value / pullThreshold, 1)
            TimelineView(.animation(paused: !state.holding)) { timeline in
                arc(at: timeline.date)
                    .stroke(color, style: StrokeStyle(lineWidth: arcSize * arcStroke, lineCap: .round))
            }
            .frame(width: arcSize, height: arcSize)
            .scaleEffect(opened)
            .opacity(opened)
            .offset(y: top + (opened * pullThreshold - arcSize) / 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// 现在这一步的圆弧：跟手拉出来的按拉了几成从正上方顺时针画出来并跟着手转；刷新时转圈；刷新完从当时的长度长成一整圈
    private func arc(at date: Date) -> ArcShape {
        let width = arcSize * arcStroke
        switch state.stage {
        case .off:
            let share = Double(min(distance.value / pullThreshold, 1))
            return ArcShape(start: share * pullTurn - 90, share: share * fullPullArc, width: width)
        case .spinning(let since):
            let t = date.timeIntervalSince(since)
            return ArcShape(start: Spin.turn(t), share: Spin.sweep(t), width: width)
        case .closing(let since, let at, let from):
            let duration = closeDuration * (1 - from) / (1 - Spin.shortest)
            let progress = min(max(date.timeIntervalSince(at) / max(duration, 0.001), 0), 1)
            let eased = closeCurve.value(at: progress)
            return ArcShape(start: Spin.turn(date.timeIntervalSince(since)), share: from + (1 - from) * eased, width: width)
        case .closed:
            return ArcShape(start: -90, share: 1, width: width)
        }
    }
}
