import SwiftUI

private let rowHeight: CGFloat = 52
private let rowPadding = EdgeInsets(top: 9, leading: 16, bottom: 9, trailing: 16)
private let rowStart: CGFloat = 16
private let tileRadius: CGFloat = 8
private let tileGlyph: CGFloat = 19
private let lineGlyph: CGFloat = 24
private let iconGap: CGFloat = 14

/// 设置行前面图标占的宽度，自己画的图标放在这么大的格子里，和 `TileIcon`、`LineIcon` 对齐
public let settingIconSize: CGFloat = 30

/// 标题和右边的内容之间至少留多宽
private let trailingGap: CGFloat = 12

/// 右边的内容换到下一行时和标题隔多远
private let wrapGap: CGFloat = 6

/// 正常字号下值最宽多少，剩下的留给标题；字号调大时乘上字号的倍数，和字一起变大
private let valueMaxWidth: CGFloat = 200

/// 设置行前面的彩色图标块：白色图标放在 accent 色的圆角方块上
public struct TileIcon: View {
    private let icon: Image
    private let accent: ThemeColor

    public init(_ icon: Image, accent: ThemeColor) {
        self.icon = icon
        self.accent = accent
    }

    public var body: some View {
        icon.sized(tileGlyph)
            .foregroundStyle(Theme.onAccent)
            .frame(width: settingIconSize, height: settingIconSize)
            .background(accent, in: RoundedRectangle(cornerRadius: tileRadius))
    }
}

/// 设置行前面的线条图标，和标题一个颜色，占的宽度和 `TileIcon` 一样
public struct LineIcon: View {
    private let icon: Image

    public init(_ icon: Image) {
        self.icon = icon
    }

    public var body: some View {
        icon.sized(lineGlyph)
            .foregroundStyle(Theme.onSurface)
            .frame(width: settingIconSize, height: settingIconSize)
    }
}

/// 设置卡里的一行：前面可以有图标（`TileIcon`、`LineIcon`），标题下面可以有灰色的说明（warning 为 true 时是红字），右边是 trailing；
/// 标题和 trailing 排不进一行时 trailing 换到下一行靠右。tint 是标题的颜色，像按钮一样的行（"寻找更快的地址"）用主题色。
/// 设置搜索点进来要找它时会闪一下（`settingFocusTarget`）
public struct SettingRow<Icon: View, Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let warning: Bool
    private let tint: ThemeColor
    private let icon: Icon
    private let trailing: Trailing

    public init(_ title: String, subtitle: String? = nil, warning: Bool = false, tint: ThemeColor = Theme.onSurface, @ViewBuilder icon: () -> Icon, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.warning = warning
        self.tint = tint
        self.icon = icon()
        self.trailing = trailing()
    }

    public var body: some View {
        SplitRow(gap: trailingGap, lineGap: wrapGap) {
            RowTitle(title: title, subtitle: subtitle, warning: warning) { icon }
            HStack(spacing: 4) { trailing }
        }
        .frame(maxWidth: .infinity, minHeight: rowHeight - rowPadding.top - rowPadding.bottom)
        .padding(rowPadding)
        .foregroundStyle(tint)
        .settingFocusTarget(title)
    }
}

extension SettingRow where Icon == EmptyView {
    public init(_ title: String, subtitle: String? = nil, warning: Bool = false, tint: ThemeColor = Theme.onSurface, @ViewBuilder trailing: () -> Trailing) {
        self.init(title, subtitle: subtitle, warning: warning, tint: tint, icon: { EmptyView() }, trailing: trailing)
    }
}

/// 显示一项的值的一行：右边是值（一行，最宽 200 乘上字号的倍数，太长省略；nil 时不写），和标题排不进一行时换到下一行；action 不为 nil 时整行能点，最右边有箭头
public struct ValueRow<Icon: View>: View {
    private let title: String
    private let value: String?
    private let icon: Icon
    private let action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ title: String, value: String?, action: (() -> Void)? = nil, @ViewBuilder icon: () -> Icon) {
        self.title = title
        self.value = value
        self.action = action
        self.icon = icon()
    }

    public var body: some View {
        if let action {
            Button(action: action) { row.contentShape(Rectangle()) }
                .buttonStyle(.highlight)
                .foregroundStyle(Theme.onSurface)
        } else {
            row
        }
    }

    private var row: some View {
        SettingRow(title, icon: { icon }) {
            if let value {
                Text(value)
                    .textStyle(.bodyMedium)
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .lineLimit(1)
                    .frame(maxWidth: valueMaxWidth * typeSize.textScale, alignment: .trailing)
                    .fixedSize(horizontal: true, vertical: false)
            }
            if action != nil {
                Image(icon: .arrowRight).foregroundStyle(Theme.outline)
            }
        }
    }
}

extension ValueRow where Icon == EmptyView {
    public init(_ title: String, value: String?, action: (() -> Void)? = nil) {
        self.init(title, value: value, action: action) { EmptyView() }
    }
}

/// 带开关的一行，整行都能点；标题下面可以有一行灰色的说明。设置搜索点进来要找它时会闪一下
public struct SwitchRow<Icon: View>: View {
    private let title: String
    private let subtitle: String?
    @Binding private var isOn: Bool
    private let icon: Icon

    public init(_ title: String, isOn: Binding<Bool>, subtitle: String? = nil, @ViewBuilder icon: () -> Icon) {
        self.title = title
        self._isOn = isOn
        self.subtitle = subtitle
        self.icon = icon()
    }

    public var body: some View {
        ToggleRow(isOn: $isOn) {
            RowTitle(title: title, subtitle: subtitle, warning: false) { icon }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: rowHeight - rowPadding.top - rowPadding.bottom)
        .padding(rowPadding)
        .foregroundStyle(Theme.onSurface)
        .settingFocusTarget(title)
    }
}

extension SwitchRow where Icon == EmptyView {
    public init(_ title: String, isOn: Binding<Bool>, subtitle: String? = nil) {
        self.init(title, isOn: isOn, subtitle: subtitle) { EmptyView() }
    }
}

/// 设置卡里两行之间的细线，从标题开头画起；indented 为 true 时这张卡的行前面有图标
public struct SettingDivider: View {
    private let indented: Bool

    public init(indented: Bool = false) {
        self.indented = indented
    }

    public var body: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(height: 1)
            .padding(.leading, indented ? rowStart + settingIconSize + iconGap : rowStart)
    }
}

/// 设置卡里要等站点的那部分：还没取到时转圈，取不到时写原因、点了重试；和一行一样高
public struct SettingStatus: View {
    private let failure: String?
    private let retry: () -> Void

    public init(failure: String?, retry: @escaping () -> Void) {
        self.failure = failure
        self.retry = retry
    }

    public var body: some View {
        Group {
            if let failure {
                ListNote(failure, action: "重试", perform: retry)
            } else {
                ListLoading()
            }
        }
        .frame(maxWidth: .infinity, minHeight: rowHeight)
    }
}

/// 一行的左边：图标，标题和下面一行灰色的说明，warning 为 true 时说明是红字
private struct RowTitle<Icon: View>: View {
    let title: String
    let subtitle: String?
    let warning: Bool
    @ViewBuilder let icon: Icon

    var body: some View {
        HStack(spacing: 0) {
            if Icon.self != EmptyView.self {
                icon
                Spacer().frame(width: iconGap)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(title).textStyle(.bodyLarge)
                if let subtitle {
                    Text(subtitle).textStyle(.bodySmall).foregroundStyle(warning ? Theme.destructive : Theme.onSurfaceVariant)
                }
            }
        }
    }
}

/// 一行分左右两部分：两边都按完整的宽度放得下时排成一行，放不下时右边换到下一行靠右；左边自己比一行还宽时才被压窄，右边总是完整显示
public struct SplitRow: Layout {
    private let gap: CGFloat
    private let lineGap: CGFloat

    public init(gap: CGFloat = 8, lineGap: CGFloat = 4) {
        self.gap = gap
        self.lineGap = lineGap
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let (start, end) = (subviews[0], subviews[1])
        let startWidth = start.sizeThatFits(.unspecified).width
        let endSize = end.sizeThatFits(.unspecified)
        let width = proposal.width ?? startWidth + gap + endSize.width
        if startWidth + gap + endSize.width <= width {
            let left = start.sizeThatFits(ProposedViewSize(width: width - gap - endSize.width, height: nil))
            return CGSize(width: width, height: max(left.height, endSize.height))
        }
        let left = start.sizeThatFits(ProposedViewSize(width: width, height: nil))
        let right = end.sizeThatFits(ProposedViewSize(width: width, height: nil))
        return CGSize(width: width, height: left.height + lineGap + right.height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (start, end) = (subviews[0], subviews[1])
        let startWidth = start.sizeThatFits(.unspecified).width
        let endSize = end.sizeThatFits(.unspecified)
        if startWidth + gap + endSize.width <= bounds.width {
            let leftProposal = ProposedViewSize(width: bounds.width - gap - endSize.width, height: nil)
            start.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: leftProposal)
            end.place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: ProposedViewSize(endSize))
        } else {
            let full = ProposedViewSize(width: bounds.width, height: nil)
            let left = start.sizeThatFits(full)
            let right = end.sizeThatFits(full)
            start.place(at: bounds.origin, proposal: full)
            end.place(at: CGPoint(x: bounds.maxX - right.width, y: bounds.minY + left.height + lineGap), proposal: ProposedViewSize(right))
        }
    }
}
