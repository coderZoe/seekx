import SwiftUI

/// app 的品牌色：深蓝的主色配带一点蓝紫的灰，浅色深色各一套，和 Android 版同一套。
/// 名字是两端共用的设计用语：primary 主色，surface 页面，surfaceContainer… 由浅到深的几档底，outline 细线和淡字
nonisolated struct Tones: Sendable {
    var isLight: Bool
    var primary: UIColor
    var onPrimary: UIColor
    var primaryContainer: UIColor
    var onPrimaryContainer: UIColor
    var inversePrimary: UIColor
    var secondary: UIColor
    var onSecondary: UIColor
    var secondaryContainer: UIColor
    var onSecondaryContainer: UIColor
    var tertiary: UIColor
    var onTertiary: UIColor
    var tertiaryContainer: UIColor
    var onTertiaryContainer: UIColor
    var surface: UIColor
    var onSurface: UIColor
    var surfaceVariant: UIColor
    var onSurfaceVariant: UIColor
    var inverseSurface: UIColor
    var inverseOnSurface: UIColor
    var outline: UIColor
    var outlineVariant: UIColor
    var scrim: UIColor
    var surfaceContainerLowest: UIColor
    var surfaceContainerLow: UIColor
    var surfaceContainer: UIColor
    var surfaceContainerHigh: UIColor
    var surfaceContainerHighest: UIColor

    /// 浅色模式
    static let light = Tones(
        isLight: true,
        primary: UIColor(rgb: 0x39608F),
        onPrimary: UIColor(rgb: 0xFFFFFF),
        primaryContainer: UIColor(rgb: 0xD3E4FF),
        onPrimaryContainer: UIColor(rgb: 0x001C38),
        inversePrimary: UIColor(rgb: 0xA3C9FE),
        secondary: UIColor(rgb: 0x545F70),
        onSecondary: UIColor(rgb: 0xFFFFFF),
        secondaryContainer: UIColor(rgb: 0xD7E3F8),
        onSecondaryContainer: UIColor(rgb: 0x111C2B),
        tertiary: UIColor(rgb: 0x6C5677),
        onTertiary: UIColor(rgb: 0xFFFFFF),
        tertiaryContainer: UIColor(rgb: 0xF5D9FF),
        onTertiaryContainer: UIColor(rgb: 0x261431),
        surface: UIColor(rgb: 0xF8F9FF),
        onSurface: UIColor(rgb: 0x191C20),
        surfaceVariant: UIColor(rgb: 0xDFE2EB),
        onSurfaceVariant: UIColor(rgb: 0x43474E),
        inverseSurface: UIColor(rgb: 0x111418),
        inverseOnSurface: UIColor(rgb: 0xE1E2E8),
        outline: UIColor(rgb: 0x71757D),
        outlineVariant: UIColor(rgb: 0xC3C6CF),
        scrim: UIColor(rgb: 0x000000),
        surfaceContainerLowest: UIColor(rgb: 0xFFFFFF),
        surfaceContainerLow: UIColor(rgb: 0xF2F3FA),
        surfaceContainer: UIColor(rgb: 0xECEDF4),
        surfaceContainerHigh: UIColor(rgb: 0xE7E8EE),
        surfaceContainerHighest: UIColor(rgb: 0xE1E2E8)
    )

    /// 深色模式
    static let dark = Tones(
        isLight: false,
        primary: UIColor(rgb: 0xA3C9FE),
        onPrimary: UIColor(rgb: 0x00315B),
        primaryContainer: UIColor(rgb: 0x1E4876),
        onPrimaryContainer: UIColor(rgb: 0xD3E4FF),
        inversePrimary: UIColor(rgb: 0x39608F),
        secondary: UIColor(rgb: 0xBBC7DB),
        onSecondary: UIColor(rgb: 0x263141),
        secondaryContainer: UIColor(rgb: 0x3C4758),
        onSecondaryContainer: UIColor(rgb: 0xD7E3F8),
        tertiary: UIColor(rgb: 0xD8BDE3),
        onTertiary: UIColor(rgb: 0x3C2947),
        tertiaryContainer: UIColor(rgb: 0x543F5E),
        onTertiaryContainer: UIColor(rgb: 0xF5D9FF),
        surface: UIColor(rgb: 0x111418),
        onSurface: UIColor(rgb: 0xE1E2E8),
        surfaceVariant: UIColor(rgb: 0x43474E),
        onSurfaceVariant: UIColor(rgb: 0xC3C6CF),
        inverseSurface: UIColor(rgb: 0xF8F9FF),
        inverseOnSurface: UIColor(rgb: 0x191C20),
        outline: UIColor(rgb: 0x8D9199),
        outlineVariant: UIColor(rgb: 0x43474E),
        scrim: UIColor(rgb: 0x000000),
        surfaceContainerLowest: UIColor(rgb: 0x0C0E13),
        surfaceContainerLow: UIColor(rgb: 0x191C20),
        surfaceContainer: UIColor(rgb: 0x1D2024),
        surfaceContainerHigh: UIColor(rgb: 0x272A2F),
        surfaceContainerHighest: UIColor(rgb: 0x32353A)
    )

    /// 当前外观下的那一套：跟着系统，或者 app 的外观设置
    static func of(_ traits: UITraitCollection) -> Tones {
        traits.userInterfaceStyle == .dark ? dark : light
    }

    /// scheme 这种外观下的那一套，onAccent 时是画在主色实心底上的那一套
    static func of(_ scheme: ColorScheme, onAccent: Bool) -> Tones {
        switch (scheme == .dark, onAccent) {
        case (false, false): light
        case (false, true): lightOnAccent
        case (true, false): dark
        case (true, true): darkOnAccent
        }
    }

    private static let lightOnAccent = light.onAccent
    private static let darkOnAccent = dark.onAccent

    /// 画在主色实心底上的内容（自己发的私信气泡）用的一套：主色和字换成主色底上的字色，次要的字、线和浅底是它的几档透明
    private var onAccent: Tones {
        var tones = self
        tones.primary = onPrimary
        tones.onSurface = onPrimary
        tones.onSurfaceVariant = onPrimary.scaledAlpha(onAccentVariantAlpha)
        tones.outline = onPrimary.scaledAlpha(onAccentVariantAlpha)
        tones.outlineVariant = onPrimary.scaledAlpha(onAccentLineAlpha)
        tones.surfaceContainerHighest = onPrimary.scaledAlpha(onAccentFillAlpha)
        return tones
    }
}

/// 主色底上次要的字和描边、分隔线、浅底各是主色底上字色的几成
nonisolated private let onAccentVariantAlpha: CGFloat = 0.8
nonisolated private let onAccentLineAlpha: CGFloat = 0.4
nonisolated private let onAccentFillAlpha: CGFloat = 0.35
