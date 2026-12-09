import SeekXCore
import SwiftUI

/// app 的颜色：品牌色的几档，加上按用途起名的颜色。界面只用这里的名字，不写透明度数值
nonisolated public enum Theme {
    // MARK: 品牌色

    public static let primary = ThemeColor { $0.primary }
    /// 主色实心底上选中文字时两头的把手：浅色模式是主色底上的字色，深色模式是反色的主色
    public static let onAccentSelectionHandle = ThemeColor { $0.isLight ? $0.onPrimary : $0.inversePrimary }
    public static let onPrimary = ThemeColor { $0.onPrimary }
    public static let primaryContainer = ThemeColor { $0.primaryContainer }
    public static let onPrimaryContainer = ThemeColor { $0.onPrimaryContainer }
    public static let secondary = ThemeColor { $0.secondary }
    public static let secondaryContainer = ThemeColor { $0.secondaryContainer }
    public static let onSecondaryContainer = ThemeColor { $0.onSecondaryContainer }
    public static let tertiaryContainer = ThemeColor { $0.tertiaryContainer }
    public static let onTertiaryContainer = ThemeColor { $0.onTertiaryContainer }
    /// 页面的底
    public static let surface = ThemeColor { $0.surface }
    /// 页面上的字
    public static let onSurface = ThemeColor { $0.onSurface }
    public static let surfaceVariant = ThemeColor { $0.surfaceVariant }
    /// 次要的字和图标
    public static let onSurfaceVariant = ThemeColor { $0.onSurfaceVariant }
    /// 更淡的字和图标
    public static let outline = ThemeColor { $0.outline }
    public static let outlineVariant = ThemeColor { $0.outlineVariant }
    public static let surfaceContainerLowest = ThemeColor { $0.surfaceContainerLowest }
    public static let surfaceContainerLow = ThemeColor { $0.surfaceContainerLow }
    public static let surfaceContainer = ThemeColor { $0.surfaceContainer }
    public static let surfaceContainerHigh = ThemeColor { $0.surfaceContainerHigh }
    public static let surfaceContainerHighest = ThemeColor { $0.surfaceContainerHighest }

    // MARK: 底和线

    /// 细线：分隔线和边框
    public static let hairline = ThemeColor { $0.outlineVariant.scaledAlpha(0.5) }

    /// 浅底：引用、图片占位
    public static let softFill = ThemeColor { $0.surfaceContainerHighest.scaledAlpha(0.3) }

    /// 比浅底深一档：代码块、表头、输入框
    public static let fill = ThemeColor { $0.surfaceContainerHighest.scaledAlpha(0.5) }

    /// 两段内容之间的色带：浅色模式比页面深一档，深色模式更暗
    public static let sectionBand = ThemeColor { $0.isLight ? $0.surfaceContainer : $0.surfaceContainerLowest }

    /// 分组列表（"我"页、设置页）的底色和上面的卡片：浅色模式是浅灰底配白卡，深色模式是近黑的底配深灰卡
    public static let groupedBackground = ThemeColor { $0.isLight ? $0.surfaceContainer : $0.surfaceContainerLowest }
    public static let groupedCard = ThemeColor { $0.isLight ? $0.surfaceContainerLowest : $0.surfaceContainer }

    /// 分段选择的底槽和选中的那一段
    static let segmentTrack = ThemeColor { $0.isLight ? $0.surfaceContainerHigh : $0.surfaceContainerLowest }
    static let segmentThumb = ThemeColor { $0.isLight ? $0.surfaceContainerLowest : $0.surfaceContainerHighest }

    /// 弹出菜单的底：浅色模式和页面同色，靠阴影分开；深色模式用比页面亮一档的深灰
    static let menuSurface = ThemeColor { $0.isLight ? $0.surface : $0.surfaceContainerHigh }

    /// 对话框、底部操作面板和从底部升起的面板的底：浅色模式白底，深色模式比页面亮一档
    static let dialogSurface = ThemeColor { $0.isLight ? $0.surfaceContainerLowest : $0.surfaceContainerHigh }

    /// 从底部升起的编辑面板的底：浅色模式和页面同色，靠阴影分开；深色模式比页面亮半档
    public static let sheetSurface = ThemeColor { $0.isLight ? $0.surface : $0.surfaceContainer }

    /// 编辑面板里工具栏的底，和面板差一档：浅色暗一档，深色亮一档
    public static let sheetToolbar = ThemeColor { $0.isLight ? $0.surfaceContainerLow : $0.surfaceContainerHigh }

    /// 侧边抽屉的底：和页面同色，靠后面的遮罩和右边的圆角分开
    public static let drawerSurface = surface

    /// 列表里选中的那一行的底：主色淡淡的一层，半透明，铺在什么底上都一样淡；上面的字和图标用主色
    public static let selectedRow = ThemeColor { $0.primary.scaledAlpha($0.isLight ? 0.12 : 0.16) }

    /// 底部面板、侧边抽屉后面的遮罩，压暗下面的页面
    public static let panelScrim = ThemeColor { $0.scrim.scaledAlpha(0.32) }

    /// 浮着的卡片后面的遮罩：比面板的深，六成压暗
    public static let cardScrim = ThemeColor { $0.scrim.scaledAlpha(0.6) }

    // MARK: 字

    /// 没选中的标签，选中的用 onSurface 加粗
    public static let unselected = ThemeColor { $0.onSurface.scaledAlpha(0.45) }

    /// 不能点的按钮上的字
    public static let disabledContent = ThemeColor { $0.onSurface.scaledAlpha(disabledAlpha) }

    /// 淡一档的次要文字和图标
    public static let fadedText = faded(onSurfaceVariant)

    /// 比原来的颜色淡一档，用在更次要的字和图标上
    public static func faded(_ color: ThemeColor) -> ThemeColor { color.opacity(0.7) }

    /// 帖子列表里看过的帖子标题：往后退一些但还读得清，浅色下更淡，深色下更暗
    public static let visitedTitle = ThemeColor.either(light: Palette.visitedLight, dark: Palette.visitedDark)

    /// 楼层下面签名的字：比次要文字再淡一档
    static let signatureText = ThemeColor.either(light: Palette.signatureTextLight, dark: Palette.signatureTextDark)

    /// 签名里的链接：主色淡下来，比签名的字显眼一点
    static let signatureLink = ThemeColor.either(light: Palette.signatureLinkLight, dark: Palette.signatureLinkDark)

    // MARK: 强调色

    /// 彩色图标和标签用的几种颜色，按色相起名；彩色方块上的图标和字用 `onAccent`，淡底用 `accentTile` 从这些颜色淡化出来
    public static let coralAccent = ThemeColor(fixed: Palette.coral)
    public static let blueAccent = ThemeColor(fixed: Palette.blue)
    public static let mintAccent = ThemeColor(fixed: Palette.mint)
    public static let tangerineAccent = ThemeColor(fixed: Palette.tangerine)
    public static let amberAccent = ThemeColor(fixed: Palette.amber)
    public static let indigoAccent = ThemeColor(fixed: Palette.indigo)
    public static let tealAccent = ThemeColor(fixed: Palette.teal)
    public static let purpleAccent = ThemeColor(fixed: Palette.purple)
    public static let greyAccent = ThemeColor(fixed: Palette.grey)
    public static let slateAccent = ThemeColor(fixed: Palette.slate)
    public static let greenAccent = ThemeColor(fixed: Palette.green)
    public static let redAccent = ThemeColor(fixed: Palette.red)
    public static let goldAccent = ThemeColor(fixed: Palette.gold)

    /// 彩色方块上的图标和字
    public static let onAccent = ThemeColor(fixed: .white)

    /// 彩色图标的底：同一种颜色淡淡地铺在页面的底上
    public static func accentTile(_ accent: ThemeColor) -> ThemeColor {
        ThemeColor { accent.shade($0).scaledAlpha(0.12).composited(over: $0.surface) }
    }

    /// 强调色的浅底标签：底和边框都是同一种颜色淡淡地铺开
    public static func chipFill(_ accent: ThemeColor) -> ThemeColor { accent.opacity(0.08) }
    public static func chipBorder(_ accent: ThemeColor) -> ThemeColor { accent.opacity(0.1) }

    // MARK: 操作的结果

    /// 自己操作过的按钮，和网页一样用红色
    public static let reacted = ThemeColor(fixed: Palette.reactedRed)

    /// 红色的字和图标：删除、屏蔽这类操作，和报错
    public static let destructive = ThemeColor(fixed: Palette.red)

    /// 删除、屏蔽这类操作的淡红底，上面的字和图标用 `destructive`
    public static let destructiveTile = accentTile(destructive)

    /// 得到鸡腿这类加进来的数：绿色，深色模式下亮一些
    public static let gained = ThemeColor.either(light: Palette.gainedLight, dark: Palette.gainedDark)

    /// 还能用的东西：标签的字用这个颜色，底用 `accentTile` 从它淡化出来
    public static let available = gained

    /// 做成了的结果前面的淡绿圆底，上面的对勾用 `gained`；没做成的用 `destructiveTile` 和 `destructive`
    public static let doneTile = accentTile(gained)

    /// 中奖名单里的名次，红字，照网页的开奖页
    public static let lotteryRank = destructive

    /// 签到排行榜的名次：前三名照网页是红、橙、黄，其余是普通的灰字
    public static func boardPlace(_ place: Int) -> ThemeColor {
        switch place {
        case 1: redAccent
        case 2: tangerineAccent
        case 3: amberAccent
        default: onSurfaceVariant
        }
    }

    /// 没看过的提醒：未读数角标和小红点，浅色深色一样，角标上的数字用 `onUnreadMark`
    public static let unreadMark = ThemeColor(fixed: Palette.unreadRed)
    static let onUnreadMark = ThemeColor(fixed: .white)

    // MARK: 提醒和标记

    /// 要让人注意到的一条的底，比如签到页顶上签到的结果：浅色模式用深一档的蓝色淡底，和页面的底分得开；深色模式是 app 的蓝色淡化出来的底
    public static let noticeTile = ThemeColor { $0.isLight ? $0.primaryContainer : accentTile(primary).shade($0) }

    /// `noticeTile` 上的字
    public static let onNoticeTile = ThemeColor { $0.isLight ? $0.primary : $0.onPrimaryContainer }

    /// `noticeTile` 上标题下面那行说明的字，比 `onNoticeTile` 淡一些
    public static let onNoticeTileVariant = onNoticeTile.opacity(0.78)

    /// 提醒注意的淡黄底和上面的深黄字，深色模式下是暗黄底、浅黄字
    public static let cautionTile = ThemeColor.either(light: Palette.cautionTileLight, dark: Palette.cautionTileDark)
    public static let onCautionTile = ThemeColor.either(light: Palette.cautionTextLight, dark: Palette.cautionTextDark)

    /// 浮在内容上面的淡黄提醒的底，半透明，让后面的内容虚化着透出来
    public static let floatingCautionTile = cautionTile.opacity(0.8)

    /// 设置搜索点进来时，那一行闪一下的主色淡底
    public static let settingFlash = accentTile(primary)

    /// 页面处在某种筛选里时顶栏下面那条提示：主色淡底、主色的字和图标
    public static let filterBanner = accentTile(primary)
    public static let onFilterBanner = primary

    /// 金色淡底上的字，浅色模式下深一些
    public static let onGoldTile = ThemeColor.either(light: Palette.goldTextLight, dark: Palette.goldTextDark)

    /// 精品帖的标记：金色淡底、深金色的字、金色的钻石
    public static let awardTile = accentTile(goldAccent)
    public static let onAwardTile = onGoldTile
    static let awardIcon = goldAccent

    /// 精品帖标题旁的"精品"印章，本身带一点透明，压在标题右上方也看得见底下
    public static let awardSeal = ThemeColor.either(light: Palette.sealLight, dark: Palette.sealDark)

    /// 帖子要多少级才能看的标记：一直是红色淡底红字，和自己的等级无关
    static let readLimitTile = destructiveTile
    static let onReadLimitTile = destructive

    /// 帖子"只读"标记的字和细框，照网页是红色、不填底色，和阅读等级的红色淡底标签靠有没有底色分开
    static let readOnlyMark = ThemeColor.either(light: Palette.readOnly, dark: Palette.coral)

    // MARK: 等级

    /// 等级的颜色，照 B 站的用户等级：0 级灰，往上绿、青、蓝，再到琥珀、橙、红，每级不一样，高过 6 级用 6 级的；实心标签上的字用 `onAccent`
    static func levelAccent(_ level: Int) -> ThemeColor {
        ThemeColor(fixed: levelAccents[min(max(level, 0), levelAccents.count - 1)])
    }

    /// 等级淡底标签的底；onDark 为 true 时放在不管深浅模式都是深色的底上，底半透明
    static func levelTile(_ level: Int, onDark: Bool) -> ThemeColor {
        onDark ? levelAccent(level).opacity(0.24) : accentTile(levelAccent(level))
    }

    /// 等级淡底标签上的字：浅色的页面上压深一些，深色的底上提亮一些，才看得清
    static func onLevelTile(_ level: Int, onDark: Bool) -> ThemeColor {
        let accent = levelAccent(level)
        return ThemeColor { $0.isLight && !onDark ? accent.shade($0).mixed(with: .black, 0.3) : accent.shade($0).mixed(with: .white, 0.25) }
    }

    private static let levelAccents = [Palette.grey, Palette.green, Palette.teal, Palette.blue, Palette.amber, Palette.tangerine, Palette.red]

    // MARK: 深色底上

    /// 不管浅色深色模式，都铺在深色底上的字和淡白小块
    public static let contentOnDark = ThemeColor(fixed: .white)
    public static let tileOnDark = ThemeColor(fixed: UIColor.white.withAlphaComponent(0.14))

    /// 深色底上的次要文字
    public static let contentOnDarkVariant = ThemeColor(fixed: UIColor.white.withAlphaComponent(0.72))

    /// 深色底上做完了的那一档的底，比 `tileOnDark` 再淡一半
    public static let doneTileOnDark = ThemeColor(fixed: UIColor.white.withAlphaComponent(0.07))

    /// 不管浅色深色模式，都铺在深色底上的实心按钮：用深色模式的主色
    public static let solidOnDark = ThemeColor(fixed: Tones.dark.primary)
    public static let onSolidOnDark = ThemeColor(fixed: Tones.dark.onPrimary)

    /// 深色底上的淡红底，上面的字和图标用 `destructive`
    public static let destructiveTileOnDark = ThemeColor(fixed: Palette.red.withAlphaComponent(0.24))

    /// 用户主页头部从上到下渐变的两种颜色：头像的主色 tone（没有时用浅色模式的次要色）降低饱和度，上面亮一些、下面暗一些；深浅模式都是深底配白字
    public static func tonedHeader(_ tone: UIColor?) -> [ThemeColor] {
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        (tone ?? Tones.light.secondary).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        let muted = min(saturation * headerSaturationScale, headerMaxSaturation)
        return [headerTopBrightness, headerBottomBrightness].map { ThemeColor(fixed: UIColor(hue: hue, saturation: muted, brightness: $0, alpha: 1)) }
    }

    private static let headerSaturationScale: CGFloat = 0.6
    private static let headerMaxSaturation: CGFloat = 0.4
    private static let headerTopBrightness: CGFloat = 0.42
    private static let headerBottomBrightness: CGFloat = 0.26

    /// 看图时铺满屏幕的底，浅色深色模式下都是黑的
    static let viewerBackdrop = ThemeColor(fixed: .black)

    /// 裁头像时方框外面压暗的一层：框外的图还看得到，框里的一眼就分出来
    public static let cropShade = ThemeColor(fixed: UIColor.black.withAlphaComponent(0.55))

    /// 看图时顶上那一栏后面从上往下渐淡的暗色，图顶到屏幕上沿时白字也看得清
    static let viewerBarShade = [Color.black.opacity(0.45), Color.clear]

    // MARK: 标志和站点

    /// SeekX 标志的脸和竹蜻蜓
    public static let logoInk = ThemeColor.either(light: Palette.logoInk, dark: Palette.logoInkOnDark)

    /// SeekX 标志两边的弧
    public static let logoArc = ThemeColor.either(light: Palette.logoArc, dark: Palette.logoArcOnDark)

    /// 合作商家标志垫的底：照网页第一排格子取的黄色，标志是照它画的，不少带白字，深色模式也用它；底上的字用 `onLogoTile`
    public static let logoTile = ThemeColor(fixed: Palette.logoTile)
    public static let onLogoTile = ThemeColor(fixed: Tones.light.onSurface)

    /// 站点图标垫的底：站点的圆脸是透明底上的黑色，深色模式也垫浅色卡片的白，浅色时和卡片融在一起
    public static let siteIconTile = ThemeColor(fixed: Tones.light.surfaceContainerLowest)

    // MARK: 正文

    /// 正文里提示块的颜色，照网页（网页用的是 GitHub 提示块的配色）：竖条、图标和标题用它，底用 `alertFill`
    public static func alertAccent(_ kind: AlertKind) -> ThemeColor {
        switch kind {
        case .note: .either(light: Palette.alertNoteLight, dark: Palette.alertNoteDark)
        case .tip: .either(light: Palette.alertTipLight, dark: Palette.alertTipDark)
        case .important: .either(light: Palette.alertImportantLight, dark: Palette.alertImportantDark)
        case .warning: .either(light: Palette.alertWarningLight, dark: Palette.alertWarningDark)
        case .caution: .either(light: Palette.alertCautionLight, dark: Palette.alertCautionDark)
        }
    }

    /// 正文里提示块的底：它的颜色淡淡的一层
    static func alertFill(_ kind: AlertKind) -> ThemeColor { alertAccent(kind).opacity(0.08) }

    /// 代码里站点标出来的词：照网页的配色，浅色模式是 Atom One Light，深色模式是 Atom One Dark
    static func codeToken(_ token: CodeToken) -> ThemeColor {
        switch token {
        case .comment: .either(light: Palette.codeCommentLight, dark: Palette.codeCommentDark)
        case .keyword: .either(light: Palette.codeKeywordLight, dark: Palette.codeKeywordDark)
        case .tag: .either(light: Palette.codeTagLight, dark: Palette.codeTagDark)
        case .literal: .either(light: Palette.codeLiteralLight, dark: Palette.codeLiteralDark)
        case .string: .either(light: Palette.codeStringLight, dark: Palette.codeStringDark)
        case .variable: .either(light: Palette.codeVariableLight, dark: Palette.codeVariableDark)
        case .title: .either(light: Palette.codeTitleLight, dark: Palette.codeTitleDark)
        case .builtIn: .either(light: Palette.codeBuiltInLight, dark: Palette.codeBuiltInDark)
        }
    }

    /// 终端输出的代码块：浅色深色模式下都是深底浅字，和终端一样，用深色模式的卡片底和字色；文字里自带的颜色照原样显示
    static let terminalBackground = ThemeColor(fixed: Tones.dark.surfaceContainer)
    static let terminalText = ThemeColor(fixed: Tones.dark.onSurface)

    // MARK: 控件

    /// 底部提示的胶囊：浅色模式是深色，深色模式反过来是浅色；上面的字、"撤销"，和做成了、没做成两种图标
    static let toastSurface = ThemeColor { $0.inverseSurface }
    public static let onToast = ThemeColor { $0.inverseOnSurface }
    static let toastAction = ThemeColor { $0.inversePrimary }
    static let toastDone = ThemeColor.either(light: Palette.gainedDark, dark: Palette.gainedLight)
    static let toastFailed = ThemeColor.either(light: Palette.toastFailedOnDark, dark: Palette.toastFailedOnLight)

    /// 长按弹出的那排按钮：浅色模式是深色胶囊，深色模式是比页面亮一档的深灰胶囊；按钮之间隔一条细线
    static let textMenuSurface = ThemeColor { $0.isLight ? $0.inverseSurface : $0.surfaceContainerHighest }
    static let onTextMenu = ThemeColor { $0.isLight ? $0.inverseOnSurface : $0.onSurface }
    static let textMenuDivider = onTextMenu.opacity(0.22)

    /// 开关关着时的底、滑杆没走到的那段轨道、进度条的底槽：浅色模式浅灰，深色模式比卡片和对话框都亮一大截的灰，放在哪都看得清
    static let controlTrack = ThemeColor { $0.isLight ? $0.surfaceContainerHighest : $0.outlineVariant }

    /// 开关开着时的底：深色模式的主色是浅蓝，白色圆钮压在上面看不清，用中间那档蓝
    static let switchOn = ThemeColor { $0.isLight ? $0.primary : $0.inversePrimary }

    /// 开关的圆钮：浅色深色模式都是白的
    static let switchKnob = ThemeColor(fixed: .white)

    /// 按住滑杆时圆钮外面那一圈
    static let sliderHalo = primary.opacity(0.18)

    /// 二维码的底和黑块：浅色深色模式都是白底黑块
    static let qrBackground = ThemeColor(fixed: .white)
    static let qrModule = ThemeColor(fixed: .black)

    /// 淡灰的小记号：勾选框和单选圈没选时的那一圈细线、搜索框里清除按钮的圆底
    static let faintMark = outline.opacity(0.55)

    /// 占位灰块：content 淡成一成
    static func bone(_ content: ThemeColor) -> ThemeColor { content.opacity(0.1) }

    /// 灰底按钮的底：浅色模式 5% 的黑，深色模式 8% 的白，放在页面和白卡片上都看得出来
    public static let buttonFill = ThemeColor { $0.onSurface.scaledAlpha($0.isLight ? 0.05 : 0.08) }

    /// 不能点的东西整个淡到多少
    static let disabledAlpha: CGFloat = 0.38

    /// 还没得到站点确认的内容画淡一些
    public static let pendingAlpha: CGFloat = 0.6
}
