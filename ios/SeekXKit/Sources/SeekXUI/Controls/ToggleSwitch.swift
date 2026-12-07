import SwiftUI

/// 开关的大小：照苹果的开关小一号，和 14～15 号字的设置行比例协调
private let trackWidth: CGFloat = 44
private let trackHeight: CGFloat = 26
private let knob: CGFloat = 22
private let knobInset: CGFloat = 2
private let knobShadow: CGFloat = 2

/// 一行里的字和开关隔多远
private let rowGap: CGFloat = 12

/// 按住时圆钮朝另一头拉长多少，和苹果一样
private let knobStretch: CGFloat = 6

/// 圆钮滑过去先快后慢，底色渐变，按住时拉长
private let slide = Animation.timingCurve(0.3, 0.7, 0.4, 1, duration: 0.28)
private let trackFade = Animation.easeInOut(duration: 0.25)
private let stretch = Animation.easeInOut(duration: 0.15)

/// 整行能点的开关：左边是 content，右边是开关，按住这一行时圆钮朝另一头拉长
public struct ToggleRow<Content: View>: View {
    @Binding private var isOn: Bool
    private let content: Content

    public init(isOn: Binding<Bool>, @ViewBuilder content: () -> Content) {
        self._isOn = isOn
        self.content = content()
    }

    public var body: some View {
        Toggle(isOn: $isOn) { content }
            .toggleStyle(RowSwitchStyle())
    }
}

/// 整行是一个按钮，按住时告诉开关拉长圆钮
private struct RowSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            configuration.label
        }
        .buttonStyle(SwitchRowPress(isOn: configuration.isOn))
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

private struct SwitchRowPress: ButtonStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: rowGap) {
            configuration.label
            ToggleSwitch(isOn: isOn, pressed: configuration.isPressed)
        }
        .contentShape(Rectangle())
    }
}

/// 开关：照苹果的样子小一号，关着是浅灰实心的底，开着整个变成主色，白色圆钮滑过去；按住时圆钮朝另一头拉长
private struct ToggleSwitch: View {
    let isOn: Bool
    let pressed: Bool

    var body: some View {
        let grow = pressed ? knobStretch : 0
        Capsule()
            .fill(isOn ? Theme.switchOn : Theme.controlTrack)
            .animation(trackFade, value: isOn)
            .frame(width: trackWidth, height: trackHeight)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(Theme.switchKnob)
                    .frame(width: knob + grow, height: knob)
                    .shadow(color: .black.opacity(0.2), radius: knobShadow, y: knobShadow / 2)
                    .offset(x: knobInset + (trackWidth - knob - grow - knobInset * 2) * (isOn ? 1 : 0))
                    .animation(slide, value: isOn)
                    .animation(stretch, value: pressed)
            }
    }
}
