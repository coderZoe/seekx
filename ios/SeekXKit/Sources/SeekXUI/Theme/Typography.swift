import CoreText
import SwiftUI

/// 一种用途的字：字号、行高、粗细，中文不加字间距。字号跟着系统的文字大小设置放大，行高跟着一起放大。
/// 字体用系统的（中文是苹方），等宽的用系统的等宽字体
public struct TextStyle: Equatable, Sendable {
    public let size: CGFloat
    public let lineHeight: CGFloat
    public let weight: Font.Weight
    let monospaced: Bool
    let tracking: CGFloat

    init(_ size: CGFloat, _ lineHeight: CGFloat, _ weight: Font.Weight, monospaced: Bool = false, tracking: CGFloat = 0) {
        self.size = size
        self.lineHeight = lineHeight
        self.weight = weight
        self.monospaced = monospaced
        self.tracking = tracking
    }

    /// 帖子标题和名字
    public static let headlineSmall = TextStyle(20, 28, .semibold)
    /// 顶栏标题
    public static let titleLarge = TextStyle(17, 24, .semibold)
    /// 列表里的帖子标题和小标题
    public static let titleMedium = TextStyle(16, 23, .semibold)
    /// 人名
    public static let titleSmall = TextStyle(14, 20, .semibold)
    /// 输入框
    public static let bodyLarge = TextStyle(16, 24, .regular)
    /// 正文
    public static let bodyMedium = TextStyle(14, 21, .regular)
    /// 时间、计数、说明
    public static let bodySmall = TextStyle(12, 16, .regular)
    /// 按钮
    public static let labelLarge = TextStyle(14, 20, .medium)
    /// 小按钮
    public static let labelMedium = TextStyle(12, 16, .medium)
    /// 标签、楼层号
    public static let labelSmall = TextStyle(11, 14, .medium)

    /// 大号数字：主页和"我"页的关注、粉丝、鸡腿这些统计
    public static let number = TextStyle(17, 22, .semibold)
    /// 楼层上的小角标
    static let badge = TextStyle(10, 11, .semibold)
    /// 大按钮上的字
    static let largeButton = TextStyle(16, 22, .medium)
    /// 比正文小一号的正文
    public static let compactBody = TextStyle(13, 19, .regular)
    /// 代码块里的代码
    public static let code = TextStyle(13, 19.5, .regular, monospaced: true)
    /// 楼层下面的签名：比正文小，12 号，行高留松一点，两行刚好是网页签名的高度
    public static let signature = TextStyle(12, 18, .regular)
    /// 精品帖标题旁印章上的"精品"
    public static let seal = TextStyle(15, 18, .heavy, tracking: 1)
    /// app 的名字 SeekX，登录页标志下面
    public static let brandName = TextStyle(28, 34, .bold, tracking: -0.3)
    /// 金额的大数字：输入金额、收款码上的数额、鸡腿和星辰记录最上面的数
    public static let amount = TextStyle(28, 34, .semibold)

    /// 同样大小、换成 weight 粗细的字
    func weighted(_ weight: Font.Weight) -> TextStyle {
        TextStyle(size, lineHeight, weight, monospaced: monospaced, tracking: tracking)
    }

    /// 同样大小、换成等宽字体：邀请码这类要一个个字符看清的
    public var fixedWidth: TextStyle {
        TextStyle(size, lineHeight, weight, monospaced: true, tracking: tracking)
    }

    /// 正文里 h1 到 h6 的标题，照网页正文的样式：字号是正文的几倍，行高是字号的几倍，加粗
    static func heading(_ level: Int) -> TextStyle {
        let sizes: [CGFloat] = [2, 17.0 / 14, 16.0 / 14, 1.1, 1, 0.67]
        let lineHeights: [CGFloat] = [1.5, 1.5, 1.25, 1.25, 1.25, 1.25]
        let index = min(max(level, 1), sizes.count) - 1
        let size = bodyMedium.size * sizes[index]
        return TextStyle(size, size * lineHeights[index], .bold)
    }

    /// 按文字大小设置放大 scale 倍后的字体
    func font(scale: CGFloat) -> Font {
        .system(size: size * scale, weight: weight, design: monospaced ? .monospaced : .default)
    }

    /// 按文字大小设置放大 scale 倍后，给 UIKit 用的字体
    public func uiFont(scale: CGFloat) -> UIFont {
        monospaced
            ? .monospacedSystemFont(ofSize: size * scale, weight: weight.uiFontWeight)
            : .systemFont(ofSize: size * scale, weight: weight.uiFontWeight)
    }

    /// 放大 scale 倍后行与行之间要补的空隙：中文一行的高度由系统换上的中文字体决定，补到行高为止
    public func lineSpacing(scale: CGFloat) -> CGFloat {
        max(0, lineHeight * scale - TextMetrics.chineseLineHeight(of: uiFont(scale: scale)))
    }
}

extension View {
    /// 用 style 这种字：字号、粗细、行高，跟着系统的文字大小设置放大
    public func textStyle(_ style: TextStyle) -> some View {
        modifier(TextStyleModifier(style: style))
    }

    /// 栏（顶栏、底部栏）里的字最多放大到辅助功能以外最大的那一档：栏的宽高是定的，字再大就放不下。
    /// 系统的标签栏、导航栏也是这样，更大的字号靠长按栏里的项目，由系统弹出放大的样子（大内容查看器）
    public func barTextSize() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

private struct TextStyleModifier: ViewModifier {
    let style: TextStyle
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        let scale = typeSize.textScale
        content
            .font(style.font(scale: scale))
            .tracking(style.tracking)
            .lineSpacing(style.lineSpacing(scale: scale))
    }
}

extension DynamicTypeSize {
    /// 这一档文字大小比默认那档放大多少倍，照系统正文的放大比例
    public var textScale: CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: contentSizeCategory)
        return UIFontMetrics(forTextStyle: .body).scaledValue(for: 100, compatibleWith: traits) / 100
    }

    private var contentSizeCategory: UIContentSizeCategory {
        switch self {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        @unknown default: .large
        }
    }
}

extension Font.Weight {
    var uiFontWeight: UIFont.Weight {
        switch self {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        case .black: .black
        default: .regular
        }
    }
}

/// 文字排出来的尺寸
enum TextMetrics {
    private static var chineseLineHeights: [UIFont: CGFloat] = [:]

    /// font 排中文时一行多高：系统字体里没有汉字，排中文时换上的字体（苹方）说了算
    static func chineseLineHeight(of font: UIFont) -> CGFloat {
        if let cached = chineseLineHeights[font] { return cached }
        let sample = "中" as CFString
        let fallback = CTFontCreateForString(font as CTFont, sample, CFRange(location: 0, length: CFStringGetLength(sample)))
        let height = max(font.lineHeight, CTFontGetAscent(fallback) + CTFontGetDescent(fallback) + CTFontGetLeading(fallback))
        chineseLineHeights[font] = height
        return height
    }
}
