import SwiftUI

private let statBone: CGFloat = 24
private let unknownNumber = "—"
private let countIcon: CGFloat = 14

/// 一项统计：数字后面跟着它的名字，两者按文字基线对齐；value 为 nil 时 waiting 为 true 画占位，否则显示横线；数字用 numberStyle 和 color，名字用 labelColor
public struct Stat: View {
    private let value: Int?
    private let label: String
    private let waiting: Bool
    private let numberStyle: TextStyle
    private let color: ThemeColor?
    private let labelColor: ThemeColor

    public init(value: Int?, label: String, waiting: Bool, numberStyle: TextStyle = .titleSmall, color: ThemeColor? = nil, labelColor: ThemeColor = Theme.onSurfaceVariant) {
        self.value = value
        self.label = label
        self.waiting = waiting
        self.numberStyle = numberStyle
        self.color = color
        self.labelColor = labelColor
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            if let color {
                number.foregroundStyle(color)
            } else {
                number
            }
            Text(label).textStyle(.bodySmall).foregroundStyle(labelColor)
        }
    }

    /// 数字，没给颜色时用外面的字色
    private var number: some View {
        Group {
            if let value {
                Text(verbatim: String(value))
            } else if waiting {
                // 一个看不见的数字撑出高度和基线，等数字的时候名字已经在原位，数字来了不跳
                Text("0").hidden().frame(width: statBone).overlay { TextBone(numberStyle) }
            } else {
                Text(unknownNumber)
            }
        }
        .textStyle(numberStyle)
    }
}

/// 次要信息的小字
public struct MetaText: View {
    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text).textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant).lineLimit(1)
    }
}

/// 浏览数、评论数、收藏数：小图标后面跟着数，一万以上写成"x.x万"
public struct MetaCount: View {
    private let icon: Icon
    private let count: Int?

    public static func views(_ count: Int?) -> MetaCount { MetaCount(icon: .views, count: count) }
    public static func comments(_ count: Int?) -> MetaCount { MetaCount(icon: .comments, count: count) }
    public static func collections(_ count: Int?) -> MetaCount { MetaCount(icon: .star, count: count) }

    public var body: some View {
        HStack(spacing: 3) {
            Image(icon: icon).sized(countIcon).foregroundStyle(Theme.onSurfaceVariant)
            MetaText(compactCount(count))
        }
    }
}
