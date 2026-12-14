import SwiftUI

private let tagRadius: CGFloat = 6
private let tagOutlineWidth: CGFloat = 1
private let tagPaddingH: CGFloat = 6
private let tagPaddingV: CGFloat = 2
private let compactTagRadius: CGFloat = 4
private let compactTagPaddingH: CGFloat = 4
private let compactTagPaddingV: CGFloat = 1

/// 标签的大小：regular 是单独放的标签，compact 是跟在人名后面的小角标
public enum TagSize: Sendable {
    case regular, compact

    var textStyle: TextStyle { self == .compact ? .badge : .labelSmall }
}

/// 小标签。color 和 background 是字和底的颜色，不给时是分区名那样的中性色
public struct Tag: View {
    private let text: String
    private let color: ThemeColor
    private let background: ThemeColor
    private let size: TagSize

    public init(_ text: String, color: ThemeColor = Theme.onSecondaryContainer, background: ThemeColor = Theme.secondaryContainer, size: TagSize = .regular) {
        self.text = text
        self.color = color
        self.background = background
        self.size = size
    }

    public var body: some View {
        Text(text)
            .textStyle(size.textStyle)
            .foregroundStyle(color)
            .lineLimit(1)
            .tagBackground(background, size: size)
    }
}

extension View {
    /// 标签的内边距。pill 为 true 时是两头半圆的胶囊形，左右多留一些
    public func tagPadding(size: TagSize, pill: Bool = false) -> some View {
        let compact = size == .compact
        return padding(.horizontal, compact && !pill ? compactTagPaddingH : tagPaddingH)
            .padding(.vertical, compact ? compactTagPaddingV : tagPaddingV)
    }

    /// 标签的底和内边距，形状见 `tagShape`
    public func tagBackground(_ fill: ThemeColor, size: TagSize, pill: Bool = false) -> some View {
        tagPadding(size: size, pill: pill).background(fill, in: tagShape(size: size, pill: pill))
    }

    /// 只画一圈细线、不填底色的小标签外形，大小和内边距和 `tagBackground` 一样
    public func tagOutline(_ color: ThemeColor, size: TagSize) -> some View {
        tagPadding(size: size)
            .overlay {
                RoundedRectangle(cornerRadius: size == .compact ? compactTagRadius : tagRadius)
                    .strokeBorder(color, lineWidth: tagOutlineWidth)
            }
    }
}

/// 标签的形状：胶囊，或者小圆角
func tagShape(size: TagSize, pill: Bool) -> AnyShape {
    pill ? AnyShape(Capsule()) : AnyShape(RoundedRectangle(cornerRadius: size == .compact ? compactTagRadius : tagRadius))
}

/// 普通大小的 `Tag` 的占位，和标签一样高
public struct TagBone: View {
    private let width: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(width: CGFloat) {
        self.width = width
    }

    public var body: some View {
        Bone(RoundedRectangle(cornerRadius: tagRadius))
            .frame(width: width, height: TextStyle.labelSmall.lineHeight * typeSize.textScale + tagPaddingV * 2)
    }
}

/// 等级标签，每一级一种颜色：solid 为 true 时是实心白字，否则是淡底彩字，onDark 为 true 时放在不管深浅模式都是深色的底上
public struct LevelTag: View {
    private let level: Int
    private let size: TagSize
    private let solid: Bool
    private let onDark: Bool

    public init(level: Int, size: TagSize = .regular, solid: Bool = false, onDark: Bool = false) {
        self.level = level
        self.size = size
        self.solid = solid
        self.onDark = onDark
    }

    public var body: some View {
        if solid {
            Tag("Lv \(level)", color: Theme.onAccent, background: Theme.levelAccent(level), size: size)
        } else {
            Tag("Lv \(level)", color: Theme.onLevelTile(level, onDark: onDark), background: Theme.levelTile(level, onDark: onDark), size: size)
        }
    }
}

/// 等级进度条，颜色和这一级的等级标签一样
public struct LevelBar: View {
    private let level: Int
    private let fraction: Double

    public init(level: Int, fraction: Double) {
        self.level = level
        self.fraction = fraction
    }

    public var body: some View {
        ProgressBar(fraction: fraction, color: Theme.levelAccent(level))
    }
}

/// 角标最多写到这个数，再多写成"99+"
private let maxShown = 99

/// 角标最矮的高度
private let badgeMinHeight: CGFloat = 16

/// 没看过的条数，红色角标：一位数时是个圆，位数多了变长
public struct UnreadBadge: View {
    private let count: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(count: Int) {
        self.count = count
    }

    /// 角标的高度：至少 16，字放大时跟着字高
    static func height(_ typeSize: DynamicTypeSize) -> CGFloat {
        max(badgeMinHeight, TextStyle.labelSmall.lineHeight * typeSize.textScale)
    }

    /// 角标伸出 `withUnreadBadge` 那一块上沿的高度，是角标高度的一半：放带角标的东西时上方要留出这么多，角标才不会被切掉
    public static func overhang(_ typeSize: DynamicTypeSize) -> CGFloat {
        height(typeSize) / 2
    }

    public var body: some View {
        let height = Self.height(typeSize)
        Text(verbatim: count > maxShown ? "\(maxShown)+" : String(count))
            .textStyle(.labelSmall)
            .foregroundStyle(Theme.onUnreadMark)
            .padding(.horizontal, 4)
            .frame(minWidth: height, minHeight: height, maxHeight: height)
            .background(Theme.unreadMark, in: Capsule())
            .fixedSize()
    }
}

extension View {
    /// 在右上角标出没看过的条数，没有就不标：一位数的角标圆心压在右上角上，位数多了往右长
    public func unreadBadge(_ count: Int) -> some View {
        BadgePlacement {
            self
            if count > 0 {
                UnreadBadge(count: count)
            }
        }
    }
}

/// 第一个是被标的那一块，大小就是它的大小；第二个（有的话）是角标，左边离右上角半个角标高，上边伸出去半个角标高
private struct BadgePlacement: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(proposal)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        guard subviews.count > 1 else { return }
        let badge = subviews[1].sizeThatFits(.unspecified)
        subviews[1].place(at: CGPoint(x: bounds.maxX - badge.height / 2, y: bounds.minY - badge.height / 2), proposal: ProposedViewSize(badge))
    }
}
