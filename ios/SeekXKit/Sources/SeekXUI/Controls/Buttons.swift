import SwiftUI

/// 有底的按钮的大小。高度是最少的高度，字放大时按钮跟着变高；不管多大，能按到的范围都至少 48 见方
public enum ButtonSize: Sendable {
    /// 整行宽，页面上最主要的那件事
    case large
    /// 一排并列的，或者放在页面中间的
    case medium
    /// 列表行右边和顶栏里的
    case small

    /// 最少多高，按钮的占位照它画
    public var height: CGFloat {
        switch self {
        case .large: 50
        case .medium: 40
        case .small: 32
        }
    }

    var padding: CGFloat {
        switch self {
        case .large: 24
        case .medium: 16
        case .small: 14
        }
    }
}

/// 有底的按钮的颜色：平常的底色和字色，不能点时的底色和字色
public struct ButtonLook: Sendable {
    public let container: ThemeColor
    public let content: ThemeColor
    public let disabledContainer: ThemeColor
    public let disabledContent: ThemeColor

    public init(container: ThemeColor, content: ThemeColor, disabledContainer: ThemeColor = Theme.buttonFill, disabledContent: ThemeColor = Theme.disabledContent) {
        self.container = container
        self.content = content
        self.disabledContainer = disabledContainer
        self.disabledContent = disabledContent
    }

    /// 实心按钮：主色底白字，用在页面上最主要的那件事
    public static let solid = ButtonLook(container: Theme.primary, content: Theme.onPrimary)

    /// 灰底按钮：灰底主色字，一般的按钮都用它
    public static let soft = ButtonLook(container: Theme.buttonFill, content: Theme.primary)

    /// 危险操作的按钮：灰底红字
    public static let destructive = ButtonLook(container: Theme.buttonFill, content: Theme.destructive)
}

private let iconSize: CGFloat = 16
private let iconGap: CGFloat = 4
private let spinnerGap: CGFloat = 6
private let verticalPadding: CGFloat = 6

/// 只有字的按钮的最少高度和左右留白
private let plainHeight: CGFloat = 40
private let plainPadding: CGFloat = 12

/// 只有图标的按钮的大小，能按到的范围另外扩到 48
private let iconButtonSize: CGFloat = 40

/// 圆形实心按钮里的图标
private let circleIconSize: CGFloat = 20

/// 换颜色时渐变的时长
private let stateFade = Animation.easeInOut(duration: 0.22)

/// 有底的胶囊按钮，字前面可以带一个图标：按下时整个变淡，能不能点换了时颜色渐变过去；
/// 不能点（`.disabled`）时换成不能点的颜色，busy 时图标的位置换成小转圈、点了没反应；fills 为 true 时占满给它的宽度（整行的大按钮、一排平分的按钮）；minWidth 是最窄多宽，字少时胶囊也有这么宽
public struct CapsuleButton: View {
    private let text: String
    private let size: ButtonSize
    private let look: ButtonLook
    private let icon: Image?
    private let busy: Bool
    private let fills: Bool
    private let minWidth: CGFloat?
    private let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    public init(
        _ text: String,
        size: ButtonSize = .medium,
        look: ButtonLook = .soft,
        icon: Image? = nil,
        busy: Bool = false,
        fills: Bool = false,
        minWidth: CGFloat? = nil,
        action: @escaping () -> Void
    ) {
        self.text = text
        self.size = size
        self.look = look
        self.icon = icon
        self.busy = busy
        self.fills = fills
        self.minWidth = minWidth
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            ButtonLabel(text: text, icon: icon, busy: busy, style: size == .large ? .largeButton : .labelLarge, oneLine: true)
                .foregroundStyle((isEnabled ? look.content : look.disabledContent).color)
                .padding(.horizontal, size.padding)
                .padding(.vertical, verticalPadding)
                .frame(minWidth: minWidth, maxWidth: fills ? .infinity : nil, minHeight: size.height)
                .background((isEnabled ? look.container : look.disabledContainer).color, in: Capsule())
                .animation(stateFade, value: isEnabled)
                .minimumTapTarget()
        }
        .buttonStyle(.fade)
        .allowsHitTesting(!busy)
    }
}

/// 只有字的按钮，字前面可以带一个图标：按下时变淡，不能点时整个淡到 38%，busy 时字前面一个小转圈、点了没反应
public struct PlainTextButton: View {
    private let text: String
    private let color: ThemeColor
    private let icon: Image?
    private let busy: Bool
    private let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    public init(_ text: String, color: ThemeColor = Theme.primary, icon: Image? = nil, busy: Bool = false, action: @escaping () -> Void) {
        self.text = text
        self.color = color
        self.icon = icon
        self.busy = busy
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            ButtonLabel(text: text, icon: icon, busy: busy, style: .labelLarge, oneLine: false)
                .foregroundStyle(color)
                .padding(.horizontal, plainPadding)
                .padding(.vertical, verticalPadding)
                .frame(minHeight: plainHeight)
                .minimumTapTarget()
        }
        .buttonStyle(.plainFade)
        .opacity(isEnabled ? 1 : Theme.disabledAlpha)
        .allowsHitTesting(!busy)
    }
}

/// 只有图标的按钮，图标颜色默认跟着外面的字色：按下时变淡，不能点时整个淡到 38%；字号调到辅助功能那几档时长按由系统放大显示图标和 label。
/// 给了 size 时按这么大排（提示条、气泡旁边这类挤的地方），能按到的范围照样往外扩到 48 见方
public struct PlainIconButton<Content: View>: View {
    private let label: String
    private let size: CGFloat?
    private let action: () -> Void
    private let content: Content
    @Environment(\.isEnabled) private var isEnabled

    /// label 是读屏念的这个按钮做什么
    public init(_ label: String, size: CGFloat? = nil, action: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.label = label
        self.size = size
        self.action = action
        self.content = content()
    }

    public var body: some View {
        Button(action: action) {
            content
                .frame(width: size ?? iconButtonSize, height: size ?? iconButtonSize)
                .minimumTapTarget()
                .environment(\.compactTapTargets, size != nil)
                // 读屏念的名字挂在图标这一块上，它就是按钮里读屏能读的元素。图标是装饰图，名字只挂在按钮外面时，
                // iOS 16 上第一次切到的根页里，顶栏这种按钮的读屏位置是零，读屏摸不到（2026-12-16 实测）
                .accessibilityElement()
                .accessibilityLabel(label)
        }
        .buttonStyle(.plainFade)
        .opacity(isEnabled ? 1 : Theme.disabledAlpha)
        .accessibilityShowsLargeContentViewer {
            Label { Text(label) } icon: { content }
        }
    }
}

/// 只有图标的圆形实心按钮：按下时整个变淡，busy 时图标换成小转圈、点了没反应；给了 size 时圆按这么大排，能按到的范围照样至少 48 见方
public struct CircleIconButton: View {
    private let icon: Image
    private let label: String
    private let look: ButtonLook
    private let size: CGFloat?
    private let busy: Bool
    private let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    /// label 是读屏念的这个按钮做什么
    public init(_ icon: Image, label: String, look: ButtonLook = .solid, size: CGFloat? = nil, busy: Bool = false, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.look = look
        self.size = size
        self.busy = busy
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            let content = (isEnabled ? look.content : look.disabledContent).color
            Group {
                if busy {
                    ArcSpinner(size: circleIconSize, color: content)
                } else {
                    icon.sized(circleIconSize).foregroundStyle(content)
                }
            }
            .frame(width: size ?? iconButtonSize, height: size ?? iconButtonSize)
            .background((isEnabled ? look.container : look.disabledContainer).color, in: Circle())
            .animation(stateFade, value: isEnabled)
            .minimumTapTarget()
            .environment(\.compactTapTargets, size != nil)
        }
        .buttonStyle(.fade)
        .allowsHitTesting(!busy)
        .accessibilityLabel(label)
    }
}

/// 按钮上的图标和字：busy 时图标的位置换成小转圈，没有图标时转圈和字一样大、放在字前面
private struct ButtonLabel: View {
    let text: String
    let icon: Image?
    let busy: Bool
    let style: TextStyle
    let oneLine: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 0) {
            if busy, icon != nil {
                ArcSpinner(size: iconSize)
                Spacer().frame(width: iconGap)
            } else if busy {
                ArcSpinner(size: style.size * typeSize.textScale)
                Spacer().frame(width: spinnerGap)
            } else if let icon {
                icon.sized(iconSize)
                Spacer().frame(width: iconGap)
            }
            Text(text)
                .textStyle(style)
                .multilineTextAlignment(.center)
                .lineLimit(oneLine ? 1 : nil)
        }
    }
}
