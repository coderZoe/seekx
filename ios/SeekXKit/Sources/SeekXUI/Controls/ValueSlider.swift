import SwiftUI

private let thumb: CGFloat = 20
private let track: CGFloat = 4

/// 按住或拖动时圆钮外面那一圈淡色伸出去多少
private let halo: CGFloat = 9
private let haloFade = Animation.easeInOut(duration: 0.15)

/// 滑杆：细轨道，走过的部分是主色，主色的小圆钮，按住拖动时外面有一圈淡色；点一下跳过去，拖着走；读屏时上下滑动调值，一次一成，
/// 念的是 valueText 给的话，不给时念走到了几成
public struct ValueSlider: View {
    @Binding private var value: Double
    private let range: ClosedRange<Double>
    private let valueText: ((Double) -> String)?
    @State private var holding = false

    public init(value: Binding<Double>, in range: ClosedRange<Double>, valueText: ((Double) -> String)? = nil) {
        self._value = value
        self.range = range
        self.valueText = valueText
    }

    public var body: some View {
        GeometryReader { proxy in
            let usable = max(proxy.size.width - thumb, 0)
            let x = thumb / 2 + usable * fraction
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.controlTrack).frame(height: track)
                Capsule().fill(Theme.primary).frame(width: x, height: track)
                Circle()
                    .fill(Theme.sliderHalo)
                    .frame(width: thumb + 2 * halo, height: thumb + 2 * halo)
                    .opacity(holding ? 1 : 0)
                    .animation(haloFade, value: holding)
                    .position(x: x, y: proxy.size.height / 2)
                Circle()
                    .fill(Theme.primary)
                    .frame(width: thumb, height: thumb)
                    .position(x: x, y: proxy.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        holding = true
                        set(fraction: usable > 0 ? (drag.location.x - thumb / 2) / usable : 0)
                    }
                    .onEnded { _ in holding = false }
            )
        }
        .frame(height: tapTarget)
        .accessibilityElement()
        .accessibilityValue(valueText?(value) ?? String(format: "%.0f%%", fraction * 100))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(fraction: fraction + 0.1)
            case .decrement: set(fraction: fraction - 0.1)
            @unknown default: break
            }
        }
    }

    /// 圆钮在轨道上走到了几成，范围是空的时候算在最左边
    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        return span > 0 ? min(max((value - range.lowerBound) / span, 0), 1) : 0
    }

    private func set(fraction: Double) {
        let clamped = min(max(fraction, 0), 1)
        value = range.lowerBound + (range.upperBound - range.lowerBound) * clamped
    }
}
