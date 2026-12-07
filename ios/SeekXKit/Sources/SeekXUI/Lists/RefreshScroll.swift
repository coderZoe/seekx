import SwiftUI

/// 拉多远开始刷新，也是刷新时内容停在多低：正好露出放圆弧的那一块
private let threshold: CGFloat = 64
private let arcSize: CGFloat = 24

/// 拉够了时圆弧画到一圈的几成：差一小截没合上，再往下拉也不会合上
private let fullPullArc = 0.9

/// 从没拉到拉够，圆弧跟着手转过多少度，看得出在动
private let pullTurn = 180.0

/// 刷新完圆弧长成一整圈用多久：从最短的一成圈长满用 0.3 秒，缺口小的按比例缩短
private let closeDuration = 0.3

/// 内容停在下面、收回去的快慢
private let settle = Animation.spring(duration: 0.3, bounce: 0)

private let space = "refresh"

/// 下拉刷新的圆弧走到了哪一步
private enum Stage {
    /// 没在刷新：显示跟手拉出来的圆弧
    case off
    /// 刷新中：从 since 起转圈
    case spinning(since: Date)
    /// 刷新完了，圆弧从 at 时的长度 from 起正长成一整圈：合上之前内容不收回去
    case closing(since: Date, at: Date, from: Double)
    /// 合上了：内容收回去，整圈跟着缩小，完全收回去后回到 off
    case closed
}

/// 能下拉刷新的列表：往下拉时内容跟着手指往下挪（系统列表自带的回弹），露出上面的细线圆弧，圆弧一点点画出来；
/// 和系统的下拉刷新一样，拉够了就换成转圈开始刷新，不用等松手，松手后内容停在圆弧下面；刷新完圆弧长成一整圈、合上，内容再收回去；indicatorTop 是内容最上面被别的东西压住多高，refresh 等刷新做完再返回，
/// 为 nil 时不能下拉刷新，往下拉只是回弹；
/// scrolled 是内容往上滚过、最上面藏到了上沿后面，顶栏靠它画分界线
public struct RefreshScroll<Content: View>: View {
    private let indicatorTop: CGFloat
    @Binding private var scrolled: Bool
    private let refresh: (() async -> Void)?
    private let content: (ScrollViewProxy) -> Content
    @State private var pulled: CGFloat = 0
    @State private var stage = Stage.off

    public init(
        indicatorTop: CGFloat = 0,
        scrolled: Binding<Bool> = .constant(false),
        refresh: (() async -> Void)?,
        @ViewBuilder content: @escaping (ScrollViewProxy) -> Content
    ) {
        self.indicatorTop = indicatorTop
        _scrolled = scrolled
        self.refresh = refresh
        self.content = content
    }

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 0)
                        .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .named(space)).minY }) { top in
                            pulled = max(top, 0)
                            if scrolled != (top < 0) { scrolled = top < 0 }
                        }
                    content(proxy)
                }
            }
            .coordinateSpace(.named(space))
            .contentMargins(.top, holding ? threshold : 0, for: .scrollContent)
            .overlay(alignment: .top) {
                // 往下拉着或正在刷新时才放圆弧；没拉时不留一个缩到 0 的视图：缩到 0 的视图位置算出来是无穷大，读屏还会留下一个空节点
                if refresh != nil, pulled > 0 || holding { indicator }
            }
            .onChange(of: pulled) { _, now in
                switch stage {
                case .off where now >= threshold: if let refresh { start(refresh) }
                case .closed where now == 0: stage = .off
                default: break
                }
            }
            .onDisappear { scrolled = false }
        }
    }

    /// 刷新时和刚刷新完内容停在下面，露出圆弧
    private var holding: Bool {
        switch stage {
        case .spinning, .closing: true
        case .off, .closed: false
        }
    }

    /// 拉够了：开始刷新，刷新完让圆弧合上，合上了内容收回去
    private func start(_ refresh: @escaping () async -> Void) {
        let since = Date.now
        withAnimation(settle) { stage = .spinning(since: since) }
        Task {
            await refresh()
            let now = Date.now
            let from = Spin.sweep(now.timeIntervalSince(since))
            stage = .closing(since: since, at: now, from: from)
            try? await Task.sleep(for: .seconds(closeDuration * (1 - from) / (1 - Spin.shortest)))
            withAnimation(settle) { stage = .closed }
        }
    }

    @ViewBuilder
    private var indicator: some View {
        let opened = min(pulled / threshold, 1)
        TimelineView(.animation(paused: !holding)) { timeline in
            arc(at: timeline.date)
                .stroke(Theme.primary, style: StrokeStyle(lineWidth: arcSize * arcStroke, lineCap: .round))
        }
        .frame(width: arcSize, height: arcSize)
        .scaleEffect(opened)
        .opacity(opened)
        .offset(y: indicatorTop + (opened * threshold - arcSize) / 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 现在这一步的圆弧：跟手拉出来的按拉了几成从正上方顺时针画出来并跟着手转；刷新时转圈；刷新完从当时的长度长成一整圈
    private func arc(at date: Date) -> ArcShape {
        let width = arcSize * arcStroke
        switch stage {
        case .off:
            let share = Double(min(pulled / threshold, 1))
            return ArcShape(start: share * pullTurn - 90, share: share * fullPullArc, width: width)
        case .spinning(let since):
            let t = date.timeIntervalSince(since)
            return ArcShape(start: Spin.turn(t), share: Spin.sweep(t), width: width)
        case .closing(let since, let at, let from):
            let duration = closeDuration * (1 - from) / (1 - Spin.shortest)
            let progress = min(max(date.timeIntervalSince(at) / max(duration, 0.001), 0), 1)
            let eased = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.4, y: 0), endControlPoint: UnitPoint(x: 0.2, y: 1)).value(at: progress)
            return ArcShape(start: Spin.turn(date.timeIntervalSince(since)), share: from + (1 - from) * eased, width: width)
        case .closed:
            return ArcShape(start: -90, share: 1, width: width)
        }
    }
}
