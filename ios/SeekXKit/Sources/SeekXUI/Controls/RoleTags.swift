import SeekXCore
import SwiftUI

/// 身份标签字前面的符号和字隔多远
private let markGap: CGFloat = 2

/// 自成一排时标签之间隔多远
private let roleGap: CGFloat = 6

/// 符号比字大一点
private let markScale: CGFloat = 1.15

/// 提醒别人小心的身份：骗子、封禁、禁言
private let warningRoles: Set<RoleKind> = [.fraud, .banned, .suspend]

/// 一个人的身份标签，提醒别人小心的排最前面，其余照站点给的顺序，放进调用处的那一行
public struct RoleMarks: View {
    private let roles: [Role]
    private let size: TagSize
    private let onDark: Bool

    public init(_ roles: [Role], size: TagSize = .regular, onDark: Bool = false) {
        self.roles = roles
        self.size = size
        self.onDark = onDark
    }

    public var body: some View {
        let warns = { (role: Role) in role.kind.map(warningRoles.contains) ?? false }
        let ordered = roles.filter(warns) + roles.filter { !warns($0) }
        ForEach(Array(ordered.enumerated()), id: \.offset) { _, role in
            RoleTag(role: role, size: size, onDark: onDark)
        }
    }
}

/// 身份标签自成一排，放不下时左右滑、超出去的直接切断；用户卡片、用户主页用它
public struct RoleTags: View {
    private let roles: [Role]
    private let onDark: Bool

    public init(_ roles: [Role], onDark: Bool = false) {
        self.roles = roles
        self.onDark = onDark
    }

    public var body: some View {
        HorizontalScroll {
            HStack(spacing: roleGap) { RoleMarks(roles, onDark: onDark) }
        }
    }
}

/// 站点给的身份称号，颜色照网页；onDark 为 true 时放在不管深浅模式都是深色的底上
private struct RoleTag: View {
    let role: Role
    let size: TagSize
    let onDark: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let look = RoleLook.of(role.kind, onDark: onDark, light: colorScheme == .light)
        HStack(spacing: markGap) {
            if let mark = look.mark {
                Text(mark.symbol)
                    .font(size.textStyle.font(scale: typeSize.textScale * markScale))
                    .foregroundStyle(mark.color)
            }
            Text(role.text)
                .textStyle(size.textStyle)
                .foregroundStyle(look.content)
        }
        .lineLimit(1)
        .modifier(RoleFill(fill: look.fill, size: size, pill: look.pill))
    }
}

/// 身份标签的底：品牌色，照网页的固定颜色，或者照网页的 CSS 渐变
private enum Fill {
    case theme(ThemeColor)
    case solid(Color)
    case css(degrees: Double, stops: [Gradient.Stop])
}

private struct RoleFill: ViewModifier {
    let fill: Fill
    let size: TagSize
    let pill: Bool

    func body(content: Content) -> some View {
        switch fill {
        case .theme(let color):
            content.tagBackground(color, size: size, pill: pill)
        case .solid(let color):
            content.tagPadding(size: size, pill: pill).background(color, in: tagShape(size: size, pill: pill))
        case .css(let degrees, let stops):
            content.tagPadding(size: size, pill: pill)
                .background { CSSGradient(degrees: degrees, stops: stops).clipShape(tagShape(size: size, pill: pill)) }
        }
    }
}

/// 一种身份标签的样子：底是纯色或渐变，content 是字的颜色，pill 是两头半圆的胶囊形，mark 是字前面的符号
private struct RoleLook {
    let fill: Fill
    let content: Color
    var pill = false
    var mark: (symbol: String, color: Color)?

    /// 每种身份的样子：浅色模式照网页的样式表，深色模式和深色底上色相不变、看不清的调亮或反过来；处罚类的是淡红底红字，没有专门颜色的是中性的标签
    static func of(_ kind: RoleKind?, onDark: Bool, light: Bool) -> RoleLook {
        let darkBehind = onDark || !light
        switch kind {
        case nil:
            return onDark ? themed(Theme.tileOnDark, Theme.contentOnDark) : themed(Theme.secondaryContainer, Theme.onSecondaryContainer)
        case .owner: return darkBehind ? ownerOnDark : owner
        case .admin: return admin
        case .developer: return developer
        case .provider, .aiService, .ispService: return onDark || light ? provider : providerDark
        case .agency: return agency
        case .partner: return partner
        case .channelOwner, .blogOwner: return channelOwner
        case .arrange: return arrange
        case .recycler: return darkBehind ? recyclerOnDark : recycler
        case .fraud, .banned, .suspend:
            return onDark ? themed(Theme.destructiveTileOnDark, Theme.destructive) : themed(Theme.accentTile(Theme.redAccent), Theme.redAccent)
        }
    }

    private static func themed(_ background: ThemeColor, _ content: ThemeColor) -> RoleLook {
        RoleLook(fill: .theme(background), content: content.color)
    }

    private static func solid(_ background: UInt32, _ content: UInt32) -> RoleLook {
        RoleLook(fill: .solid(Color(uiColor: UIColor(rgb: background))), content: Color(uiColor: UIColor(rgb: content)))
    }

    private static func gradient(_ degrees: Double, _ stops: [(CGFloat, UInt32)], content: UInt32, pill: Bool = false, mark: (String, Color)? = nil) -> RoleLook {
        let fill = Fill.css(degrees: degrees, stops: stops.map { Gradient.Stop(color: Color(uiColor: UIColor(rgb: $0.1)), location: $0.0) })
        return RoleLook(fill: fill, content: Color(uiColor: UIColor(rgb: content)), pill: pill, mark: mark)
    }

    /// 服主：网页上是黑底白字
    private static let owner = solid(0x222222, 0xFAFAFA)

    /// 服主在深色底上：黑底看不出来，反过来用浅底深字
    private static let ownerOnDark = solid(0xE6E1E9, 0x1C1B1F)

    private static let admin = solid(0x2EA44F, 0xFAFAFA)
    private static let developer = gradient(45, [(0, 0xEF00FF), (1, 0x001FFF)], content: 0xFAFAFA)

    /// 商家、AI 服务、运营商：网页上是浅橙底深橙字
    private static let provider = solid(0xFBD38D, 0xC05621)

    /// 商家这几种在深色模式的页面上：浅橙底太亮，换成深橙褐底、浅橙字。主页头部的底带颜色，仍用网页的颜色
    private static let providerDark = solid(0x4A3519, 0xFBD38D)

    private static let agency = solid(0xBB551D, 0xFFFFFF)
    private static let partner = solid(0x338FC6, 0xFFFFFF)

    /// 频道主、博主
    private static let channelOwner = solid(0x00A7FF, 0xFFFFFF)

    private static let arrange = gradient(43, [(0, 0x4158D0), (0.46, 0xC850C0), (1, 0xFFCC70)], content: 0xFFFFFF)

    /// 回收：网页上是墨绿渐变的胶囊，字前面有一个亮绿的回收符号。符号后面加 FE0E，按文字画，颜色才生效
    private static let recycleMark = ("♻\u{FE0E}", Color(uiColor: UIColor(argb: 0xB376_FF03)))
    private static let recycler = gradient(135, [(0, 0x3E4E3E), (1, 0x2F3A2F)], content: 0xFFFFFF, pill: true, mark: recycleMark)

    /// 回收在深色底上：墨绿调亮一些
    private static let recyclerOnDark = gradient(135, [(0, 0x5A705A), (1, 0x465746)], content: 0xFFFFFF, pill: true, mark: recycleMark)
}

/// 和网页的 linear-gradient 一样的渐变：degrees 是 CSS 里的角度，0 度朝上、顺时针转；渐变线的长度按 CSS 的算法，随标签的宽高变
private struct CSSGradient: View {
    let degrees: Double
    let stops: [Gradient.Stop]

    var body: some View {
        GeometryReader { proxy in
            let (width, height) = (max(proxy.size.width, 1), max(proxy.size.height, 1))
            let angle = degrees * .pi / 180
            let (dx, dy) = (sin(angle), -cos(angle))
            // 从中心沿角度方向各走半条渐变线，换成占宽高的几成
            let half = (abs(width * dx) + abs(height * dy)) / 2
            LinearGradient(
                stops: stops,
                startPoint: UnitPoint(x: 0.5 - dx * half / width, y: 0.5 - dy * half / height),
                endPoint: UnitPoint(x: 0.5 + dx * half / width, y: 0.5 + dy * half / height)
            )
        }
    }
}
