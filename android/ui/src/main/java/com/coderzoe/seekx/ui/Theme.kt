package com.coderzoe.seekx.ui

import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.LocalOverscrollFactory
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.text.selection.TextSelectionColors
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import com.coderzoe.seekx.core.AlertKind
import com.coderzoe.seekx.core.CodeToken

/** 细线：分隔线和边框 */
val ColorScheme.hairline: Color get() = outlineVariant.copy(alpha = 0.5f)

/** 浅底：引用、图片占位 */
val ColorScheme.softFill: Color get() = surfaceContainerHighest.copy(alpha = 0.3f)

/** 比浅底深一档：代码块、表头、输入框 */
val ColorScheme.fill: Color get() = surfaceContainerHighest.copy(alpha = 0.5f)

/** 自己操作过的按钮，和网页一样用红色 */
val ColorScheme.reacted: Color get() = Palette.ReactedRed

/** 没看过的提醒：未读数角标和小红点，浅色深色一样，角标上的数字用 [onUnreadMark] */
val ColorScheme.unreadMark: Color get() = Palette.UnreadRed
internal val ColorScheme.onUnreadMark: Color get() = Color.White

/** 没选中的标签，选中的用 onSurface 加粗 */
val ColorScheme.unselected: Color get() = onSurface.copy(alpha = UNSELECTED_ALPHA)

private const val UNSELECTED_ALPHA = 0.45f

/** 两段内容之间的色带：浅色模式比页面深一档，深色模式更暗 */
val ColorScheme.sectionBand: Color get() = if (isLight) surfaceContainer else surfaceContainerLowest

/** 分组列表（"我"页、设置页）的底色和上面的卡片：浅色模式是浅灰底配白卡，深色模式是近黑的底配深灰卡 */
val ColorScheme.groupedBackground: Color get() = if (isLight) surfaceContainer else surfaceContainerLowest
val ColorScheme.groupedCard: Color get() = if (isLight) surfaceContainerLowest else surfaceContainer

/** 分段选择的底槽和选中的那一段 */
internal val ColorScheme.segmentTrack: Color get() = if (isLight) surfaceContainerHigh else surfaceContainerLowest
internal val ColorScheme.segmentThumb: Color get() = if (isLight) surfaceContainerLowest else surfaceContainerHighest

/** 彩色图标和标签用的几种颜色，按色相起名；彩色方块上的图标和字用 [onAccent]，淡底用 [accentTile] 从这些颜色淡化出来 */
val ColorScheme.coralAccent: Color get() = Palette.Coral
val ColorScheme.blueAccent: Color get() = Palette.Blue
val ColorScheme.mintAccent: Color get() = Palette.Mint
val ColorScheme.tangerineAccent: Color get() = Palette.Tangerine
val ColorScheme.amberAccent: Color get() = Palette.Amber
val ColorScheme.indigoAccent: Color get() = Palette.Indigo
val ColorScheme.tealAccent: Color get() = Palette.Teal
val ColorScheme.purpleAccent: Color get() = Palette.Purple
val ColorScheme.greyAccent: Color get() = Palette.Grey
val ColorScheme.slateAccent: Color get() = Palette.Slate
val ColorScheme.greenAccent: Color get() = Palette.Green
val ColorScheme.redAccent: Color get() = Palette.Red
val ColorScheme.goldAccent: Color get() = Palette.Gold

/** 彩色方块上的图标和字 */
val ColorScheme.onAccent: Color get() = Color.White

/** 合作商家标志垫的底：照网页第一排格子取的黄色，标志是照它画的，不少带白字，深色模式也用它；底上的字用 [onLogoTile] */
val ColorScheme.logoTile: Color get() = Palette.LogoTile
val ColorScheme.onLogoTile: Color get() = LIGHT_COLORS.onSurface

/** 站点图标垫的底：站点的圆脸是透明底上的黑色，深色模式也垫浅色卡片的白，浅色时和卡片融在一起 */
val ColorScheme.siteIconTile: Color get() = LIGHT_COLORS.surfaceContainerLowest

/** 等级的颜色，照 B 站的用户等级：0 级灰，往上绿、青、蓝，再到琥珀、橙、红，每级不一样，高过 6 级用 6 级的；实心标签上的字用 [onAccent] */
internal fun ColorScheme.levelAccent(level: Int): Color = LEVEL_ACCENTS[level.coerceIn(0, LEVEL_ACCENTS.lastIndex)]

/** 等级淡底标签的底；onDark 为 true 时放在不管深浅模式都是深色的底上，底半透明 */
internal fun ColorScheme.levelTile(level: Int, onDark: Boolean): Color =
    if (onDark) levelAccent(level).copy(alpha = LEVEL_TILE_ON_DARK_ALPHA) else accentTile(levelAccent(level))

/** 等级淡底标签上的字：浅色的页面上压深一些，深色的底上提亮一些，才看得清 */
internal fun ColorScheme.onLevelTile(level: Int, onDark: Boolean): Color =
    if (isLight && !onDark) lerp(levelAccent(level), Color.Black, LEVEL_TEXT_DEEPEN) else lerp(levelAccent(level), Color.White, LEVEL_TEXT_LIGHTEN)

/** 要让人注意到的一条的底，比如签到页顶上签到的结果：浅色模式用深一档的蓝色淡底，和页面的底分得开；深色模式是 app 的蓝色淡化出来的底 */
val ColorScheme.noticeTile: Color get() = if (isLight) primaryContainer else accentTile(primary)

/** [noticeTile] 上的字 */
val ColorScheme.onNoticeTile: Color get() = if (isLight) primary else onPrimaryContainer

/** [noticeTile] 上标题下面那行说明的字，比 [onNoticeTile] 淡一些 */
val ColorScheme.onNoticeTileVariant: Color get() = onNoticeTile.copy(alpha = NOTICE_DETAIL_ALPHA)

/** 手机系统通知上 app 的颜色（通知的小图标和 app 名字）：通知栏由系统画、不跟着 app 的深浅色，用浅色模式的品牌色 */
val NotificationAccent: Color = LIGHT_COLORS.primary

/** SeekX 标志的脸和竹蜻蜓 */
val ColorScheme.logoInk: Color get() = if (isLight) Palette.LogoInk else Palette.LogoInkOnDark

/** SeekX 标志两边转动的弧 */
val ColorScheme.logoArc: Color get() = if (isLight) Palette.LogoArc else Palette.LogoArcOnDark

/** 金色淡底上的字，浅色模式下深一些 */
val ColorScheme.onGoldTile: Color get() = if (isLight) Palette.GoldTextLight else Palette.GoldTextDark

/** 精品帖的标记：金色淡底、深金色的字、金色的钻石 */
val ColorScheme.awardTile: Color get() = accentTile(Palette.Gold)
val ColorScheme.onAwardTile: Color get() = onGoldTile
internal val ColorScheme.awardIcon: Color get() = Palette.Gold

/** 精品帖标题旁的"精品"印章，本身带一点透明，压在标题右上方也看得见底下 */
val ColorScheme.awardSeal: Color get() = if (isLight) Palette.SealLight else Palette.SealDark

/** 帖子要多少级才能看的标记：一直是红色淡底红字，和自己的等级无关 */
internal val ColorScheme.readLimitTile: Color get() = destructiveTile
internal val ColorScheme.onReadLimitTile: Color get() = destructive

/** 设置搜索点进来时，那一行闪一下的主色淡底 */
val ColorScheme.settingFlash: Color get() = accentTile(primary)

/** 页面处在某种筛选里时顶栏下面那条提示：主色淡底、主色的字和图标 */
val ColorScheme.filterBanner: Color get() = accentTile(primary)
val ColorScheme.onFilterBanner: Color get() = primary

/** 帖子"只读"标记的字和细框，照网页是红色、不填底色，和阅读等级的红色淡底标签靠有没有底色分开 */
internal val ColorScheme.readOnlyMark: Color get() = if (isLight) Palette.ReadOnly else Palette.Coral

/** 红色的字和图标：删除、屏蔽这类操作，和报错 */
val ColorScheme.destructive: Color get() = Palette.Red

/** 删除、屏蔽这类操作的淡红底，上面的字和图标用 [destructive] */
val ColorScheme.destructiveTile: Color get() = accentTile(destructive)

/** 不管浅色深色模式，都铺在深色底上的字和淡白小块 */
val ColorScheme.contentOnDark: Color get() = Color.White
val ColorScheme.tileOnDark: Color get() = Color.White.copy(alpha = TILE_ON_DARK_ALPHA)

/** 深色底上的次要文字 */
val ColorScheme.contentOnDarkVariant: Color get() = Color.White.copy(alpha = CONTENT_ON_DARK_VARIANT_ALPHA)

/** 深色底上做完了的那一档的底，比 [tileOnDark] 再淡一半 */
val ColorScheme.doneTileOnDark: Color get() = Color.White.copy(alpha = DONE_TILE_ON_DARK_ALPHA)

/** 深色头部的渐变底，从上到下两种颜色：由 tone 压低饱和度、调暗得到，tone 为 null 时用品牌色里的灰蓝（浅色模式的 secondary） */
fun ColorScheme.tonedHeader(tone: Color?): List<Color> {
    val hsv = FloatArray(3)
    android.graphics.Color.colorToHSV((tone ?: LIGHT_COLORS.secondary).toArgb(), hsv)
    val saturation = minOf(hsv[1] * HEADER_SATURATION_SCALE, HEADER_MAX_SATURATION)
    return listOf(Color.hsv(hsv[0], saturation, HEADER_TOP_VALUE), Color.hsv(hsv[0], saturation, HEADER_BOTTOM_VALUE))
}

/** 不管浅色深色模式，都铺在深色底上的实心按钮：用深色模式的主色 */
val ColorScheme.solidOnDark: Color get() = DARK_COLORS.primary
val ColorScheme.onSolidOnDark: Color get() = DARK_COLORS.onPrimary

/** 深色底上的淡红底，上面的字和图标用 [destructive] */
val ColorScheme.destructiveTileOnDark: Color get() = Palette.Red.copy(alpha = DESTRUCTIVE_TILE_ON_DARK_ALPHA)

/** 帖子列表里看过的帖子标题：往后退一些但还读得清，浅色下更淡，深色下更暗 */
val ColorScheme.visitedTitle: Color get() = if (isLight) Palette.VisitedLight else Palette.VisitedDark

/** 得到鸡腿这类加进来的数：绿色，深色模式下亮一些 */
val ColorScheme.gained: Color get() = if (isLight) Palette.GainedLight else Palette.GainedDark

/** 还能用的东西：标签的字用这个颜色，底用 [accentTile] 从它淡化出来 */
val ColorScheme.available: Color get() = gained

/** 中奖名单里的名次，红字，照网页的开奖页 */
val ColorScheme.lotteryRank: Color get() = destructive

/** 签到排行榜的名次：前三名照网页是红、橙、黄，其余是普通的灰字 */
fun ColorScheme.boardPlace(place: Int): Color = when (place) {
    1 -> redAccent
    2 -> tangerineAccent
    3 -> amberAccent
    else -> onSurfaceVariant
}

/** 做成了的结果前面的淡绿圆底，上面的对勾用 [gained]；没做成的用 [destructiveTile] 和 [destructive] */
val ColorScheme.doneTile: Color get() = accentTile(gained)

internal val ColorScheme.isLight: Boolean get() = surface.luminance() > 0.5f

/** 比原来的颜色淡一档，用在更次要的字和图标上 */
internal fun ColorScheme.faded(color: Color): Color = color.copy(alpha = FADED_ALPHA)

/** 淡一档的次要文字和图标，见 [faded] */
val ColorScheme.fadedText: Color get() = faded(onSurfaceVariant)

/** 楼层下面签名的字：比次要文字再淡一档 */
internal val ColorScheme.signatureText: Color get() = if (isLight) Palette.SignatureTextLight else Palette.SignatureTextDark

/** 签名里的链接：主色淡下来，比签名的字显眼一点 */
internal val ColorScheme.signatureLink: Color get() = if (isLight) Palette.SignatureLinkLight else Palette.SignatureLinkDark

/** 强调色的浅底标签：底和边框都是同一种颜色淡淡地铺开 */
fun ColorScheme.chipFill(accent: Color): Color = accent.copy(alpha = CHIP_FILL_ALPHA)
fun ColorScheme.chipBorder(accent: Color): Color = accent.copy(alpha = CHIP_BORDER_ALPHA)

/** 看图时铺满屏幕的底，浅色深色模式下都是黑的 */
internal val ColorScheme.viewerBackdrop: Color get() = Color.Black

/** 裁头像时方框外面压暗的一层：框外的图还看得到，框里的一眼就分出来 */
val ColorScheme.cropShade: Color get() = Color.Black.copy(alpha = CROP_SHADE_ALPHA)

/** 看图时顶上那一栏后面从上往下渐淡的暗色，图顶到屏幕上沿时白字也看得清 */
internal val ColorScheme.viewerBarShade: List<Color> get() = listOf(Color.Black.copy(alpha = VIEWER_BAR_SHADE_ALPHA), Color.Transparent)

/** 终端输出的代码块：浅色深色模式下都是深底浅字，和终端一样，用深色模式的卡片底和字色；文字里自带的颜色照原样显示 */
internal val ColorScheme.terminalBackground: Color get() = DARK_COLORS.surfaceContainer
internal val ColorScheme.terminalText: Color get() = DARK_COLORS.onSurface

/** 代码里站点标出来的词：照网页的配色，浅色模式是 Atom One Light，深色模式是 Atom One Dark */
internal fun ColorScheme.codeToken(token: CodeToken): Color = when (token) {
    CodeToken.Comment -> if (isLight) Palette.CodeCommentLight else Palette.CodeCommentDark
    CodeToken.Keyword -> if (isLight) Palette.CodeKeywordLight else Palette.CodeKeywordDark
    CodeToken.Tag -> if (isLight) Palette.CodeTagLight else Palette.CodeTagDark
    CodeToken.Literal -> if (isLight) Palette.CodeLiteralLight else Palette.CodeLiteralDark
    CodeToken.String -> if (isLight) Palette.CodeStringLight else Palette.CodeStringDark
    CodeToken.Variable -> if (isLight) Palette.CodeVariableLight else Palette.CodeVariableDark
    CodeToken.Title -> if (isLight) Palette.CodeTitleLight else Palette.CodeTitleDark
    CodeToken.BuiltIn -> if (isLight) Palette.CodeBuiltInLight else Palette.CodeBuiltInDark
}

/** 还没得到站点确认的内容画淡一些 */
const val PENDING_ALPHA = 0.6f

/** 提醒注意的淡黄底和上面的深黄字，深色模式下是暗黄底、浅黄字 */
val ColorScheme.cautionTile: Color get() = if (isLight) Palette.CautionTileLight else Palette.CautionTileDark
val ColorScheme.onCautionTile: Color get() = if (isLight) Palette.CautionTextLight else Palette.CautionTextDark

/** 浮在内容上面的淡黄提醒的底，半透明，配 [frosted] 让后面的内容虚化着透出来 */
val ColorScheme.floatingCautionTile: Color get() = cautionTile.copy(alpha = FLOATING_TILE_ALPHA)

/** 正文里提示块的颜色，照网页（网页用的是 GitHub 提示块的配色）：竖条、图标和标题用它，底用 [alertFill] */
fun ColorScheme.alertAccent(kind: AlertKind): Color = when (kind) {
    AlertKind.Note -> if (isLight) Palette.AlertNoteLight else Palette.AlertNoteDark
    AlertKind.Tip -> if (isLight) Palette.AlertTipLight else Palette.AlertTipDark
    AlertKind.Important -> if (isLight) Palette.AlertImportantLight else Palette.AlertImportantDark
    AlertKind.Warning -> if (isLight) Palette.AlertWarningLight else Palette.AlertWarningDark
    AlertKind.Caution -> if (isLight) Palette.AlertCautionLight else Palette.AlertCautionDark
}

/** 正文里提示块的底：它的颜色淡淡的一层 */
internal fun ColorScheme.alertFill(kind: AlertKind): Color = alertAccent(kind).copy(alpha = ALERT_FILL_ALPHA)

private const val ALERT_FILL_ALPHA = 0.08f

/** 放在主题色实心底上的内容用的配色：字、链接、次要的字换成主题色底上的字色，代码块、引用这些浅底换成这种字色淡淡的一层 */
fun ColorScheme.onAccentScheme(): ColorScheme = copy(
    primary = onPrimary,
    onSurface = onPrimary,
    onSurfaceVariant = onPrimary.copy(alpha = ON_ACCENT_VARIANT_ALPHA),
    outline = onPrimary.copy(alpha = ON_ACCENT_VARIANT_ALPHA),
    outlineVariant = onPrimary.copy(alpha = ON_ACCENT_LINE_ALPHA),
    surfaceContainerHighest = onPrimary.copy(alpha = ON_ACCENT_FILL_ALPHA),
)

/** 底部提示的胶囊：浅色模式是深色，深色模式反过来是浅色；上面的字、"撤销"，和做成了、没做成两种图标 */
internal val ColorScheme.toastSurface: Color get() = inverseSurface
val ColorScheme.onToast: Color get() = inverseOnSurface
internal val ColorScheme.toastAction: Color get() = inversePrimary
internal val ColorScheme.toastDone: Color get() = if (isLight) Palette.GainedDark else Palette.GainedLight
internal val ColorScheme.toastFailed: Color get() = if (isLight) Palette.ToastFailedOnDark else Palette.ToastFailedOnLight

/** 选中文字、长按弹出的那排按钮：浅色模式是深色胶囊，深色模式是比页面亮一档的深灰胶囊；按钮之间隔一条细线 */
internal val ColorScheme.textMenuSurface: Color get() = if (isLight) inverseSurface else surfaceContainerHighest
internal val ColorScheme.onTextMenu: Color get() = if (isLight) inverseOnSurface else onSurface
internal val ColorScheme.textMenuDivider: Color get() = onTextMenu.copy(alpha = TEXT_MENU_DIVIDER_ALPHA)

private const val TEXT_MENU_DIVIDER_ALPHA = 0.22f

/** 选中文字的样子：底色是主色淡淡的一层，两头的把手用 handle；主色实心底上的内容用 [onAccentScheme] 换出来的配色调用，把手传页面的主色 */
fun ColorScheme.selectionColors(handle: Color = primary): TextSelectionColors =
    TextSelectionColors(handleColor = handle, backgroundColor = primary.copy(alpha = SELECTION_ALPHA))

private const val SELECTION_ALPHA = 0.24f

/** 主色实心底上选字时的把手：浅色模式是白色，深色模式用中间那档蓝 */
val ColorScheme.onAccentSelectionHandle: Color get() = if (isLight) onPrimary else inversePrimary

/** 弹出菜单的底：浅色模式和页面同色，靠阴影分开；深色模式用比页面亮一档的深灰 */
internal val ColorScheme.menuSurface: Color get() = if (isLight) surface else surfaceContainerHigh

/** 对话框、底部操作面板和从底部升起的面板的底：浅色模式白底，深色模式比页面亮一档 */
internal val ColorScheme.dialogSurface: Color get() = if (isLight) surfaceContainerLowest else surfaceContainerHigh

/** 从底部升起的编辑面板的底：浅色模式和页面同色，靠阴影分开；深色模式比页面亮半档 */
val ColorScheme.sheetSurface: Color get() = if (isLight) surface else surfaceContainer

/** 编辑面板里工具栏的底，和面板差一档：浅色暗一档，深色亮一档 */
val ColorScheme.sheetToolbar: Color get() = if (isLight) surfaceContainerLow else surfaceContainerHigh

/** 侧边抽屉的底：和页面同色，靠后面的遮罩和右边的圆角分开 */
val ColorScheme.drawerSurface: Color get() = surface

/** 列表里选中的那一行的底：主色淡淡的一层，半透明，铺在什么底上都一样淡；上面的字和图标用主色 */
val ColorScheme.selectedRow: Color get() = primary.copy(alpha = if (isLight) SELECTED_ROW_ALPHA_LIGHT else SELECTED_ROW_ALPHA_DARK)

private const val SELECTED_ROW_ALPHA_LIGHT = 0.12f
private const val SELECTED_ROW_ALPHA_DARK = 0.16f

/** 列表行、卡片按下时盖在上面的一层：所在位置的字色 content 淡淡的一层，浅底上变深、深底上变浅 */
internal fun pressedOverlay(content: Color): Color = content.copy(alpha = PRESSED_ALPHA)

/** 不能点的按钮上的字 */
val ColorScheme.disabledContent: Color get() = onSurface.copy(alpha = DISABLED_ALPHA)

/** 开关关着时的底、滑杆没走到的那段轨道、进度条的底槽：浅色模式浅灰，深色模式比卡片和对话框都亮一大截的灰，放在哪都看得清 */
internal val ColorScheme.controlTrack: Color get() = if (isLight) surfaceContainerHighest else outlineVariant

/** 开关开着时的底：深色模式的主色是浅蓝，白色圆钮压在上面看不清，和选字把手一样用中间那档蓝 */
internal val ColorScheme.switchOn: Color get() = if (isLight) primary else inversePrimary

/** 二维码的底和黑块：浅色深色模式都是白底黑块 */
internal val ColorScheme.qrBackground: Color get() = Color.White
internal val ColorScheme.qrModule: Color get() = Color.Black

/** 开关的圆钮：浅色深色模式都是白的 */
internal val ColorScheme.switchKnob: Color get() = Color.White

/** 按住滑杆时圆钮外面那一圈 */
internal val ColorScheme.sliderHalo: Color get() = primary.copy(alpha = SLIDER_HALO_ALPHA)

/** 占位灰块：content 淡成一成 */
internal fun bone(content: Color): Color = content.copy(alpha = BONE_ALPHA)

/** 淡灰的小记号：勾选框和单选圈没选时的那一圈细线、搜索框里清除按钮的圆底 */
internal val ColorScheme.faintMark: Color get() = outline.copy(alpha = FAINT_MARK_ALPHA)

private const val FAINT_MARK_ALPHA = 0.55f

/** 灰底按钮的底：浅色模式 5% 的黑，深色模式 8% 的白，放在页面和白卡片上都看得出来 */
val ColorScheme.buttonFill: Color get() = onSurface.copy(alpha = if (isLight) LIGHT_BUTTON_FILL_ALPHA else DARK_BUTTON_FILL_ALPHA)

/** 实心按钮：主色底白字，用在页面上最主要的那件事 */
val ColorScheme.solidButton: ButtonLook get() = ButtonLook(primary, onPrimary, buttonFill, disabledContent)

/** 灰底按钮：灰底主色字，一般的按钮都用它 */
val ColorScheme.softButton: ButtonLook get() = ButtonLook(buttonFill, primary, buttonFill, disabledContent)

/** 危险操作的按钮：灰底红字 */
val ColorScheme.destructiveButton: ButtonLook get() = ButtonLook(buttonFill, destructive, buttonFill, disabledContent)

private const val PRESSED_ALPHA = 0.08f
private const val FLOATING_TILE_ALPHA = 0.8f
internal const val DISABLED_ALPHA = 0.38f
private const val LIGHT_BUTTON_FILL_ALPHA = 0.05f
private const val DARK_BUTTON_FILL_ALPHA = 0.08f

/** 底部面板、侧边抽屉后面的遮罩，压暗下面的页面 */
val ColorScheme.panelScrim: Color get() = scrim.copy(alpha = PANEL_SCRIM_ALPHA)

/** 浮着的卡片后面的遮罩：比面板的深，六成压暗 */
val ColorScheme.cardScrim: Color get() = scrim.copy(alpha = CARD_SCRIM_ALPHA)

/** 彩色图标的底：同一种颜色淡淡地铺在背景上 */
fun ColorScheme.accentTile(accent: Color): Color = accent.copy(alpha = ACCENT_TILE_ALPHA).compositeOver(surface)

private const val ACCENT_TILE_ALPHA = 0.12f
private val LEVEL_ACCENTS = listOf(Palette.Grey, Palette.Green, Palette.Teal, Palette.Blue, Palette.Amber, Palette.Tangerine, Palette.Red)
private const val LEVEL_TILE_ON_DARK_ALPHA = 0.24f
private const val LEVEL_TEXT_DEEPEN = 0.3f
private const val LEVEL_TEXT_LIGHTEN = 0.25f
private const val TILE_ON_DARK_ALPHA = 0.14f
private const val CONTENT_ON_DARK_VARIANT_ALPHA = 0.72f
private const val NOTICE_DETAIL_ALPHA = 0.78f
private const val DONE_TILE_ON_DARK_ALPHA = 0.07f
private const val HEADER_SATURATION_SCALE = 0.6f
private const val HEADER_MAX_SATURATION = 0.4f
private const val HEADER_TOP_VALUE = 0.42f
private const val HEADER_BOTTOM_VALUE = 0.26f
private const val SLIDER_HALO_ALPHA = 0.18f
private const val BONE_ALPHA = 0.1f
private const val DESTRUCTIVE_TILE_ON_DARK_ALPHA = 0.24f
private const val PANEL_SCRIM_ALPHA = 0.32f
private const val CARD_SCRIM_ALPHA = 0.6f
private const val ON_ACCENT_VARIANT_ALPHA = 0.8f
private const val ON_ACCENT_LINE_ALPHA = 0.4f
private const val ON_ACCENT_FILL_ALPHA = 0.35f
private const val VIEWER_BAR_SHADE_ALPHA = 0.45f
private const val CROP_SHADE_ALPHA = 0.55f
private const val FADED_ALPHA = 0.7f
private const val CHIP_FILL_ALPHA = 0.08f
private const val CHIP_BORDER_ALPHA = 0.1f

/** 字号表，每种用途一个字号，中文不加字间距：headlineSmall 帖子标题和名字，titleLarge 顶栏标题，titleMedium 列表里的帖子标题和小标题，titleSmall 人名，bodyLarge 输入框，bodyMedium 正文，bodySmall 时间、计数、说明，labelLarge 按钮，labelMedium 小按钮，labelSmall 标签、楼层号 */
private val TYPOGRAPHY = Typography().run {
    copy(
        headlineSmall = headlineSmall.sized(20, 28, FontWeight.SemiBold),
        titleLarge = titleLarge.sized(17, 24, FontWeight.SemiBold),
        titleMedium = titleMedium.sized(16, 23, FontWeight.SemiBold),
        titleSmall = titleSmall.sized(14, 20, FontWeight.SemiBold),
        bodyLarge = bodyLarge.sized(16, 24, FontWeight.Normal),
        bodyMedium = bodyMedium.sized(14, 21, FontWeight.Normal),
        bodySmall = bodySmall.sized(12, 16, FontWeight.Normal),
        labelLarge = labelLarge.sized(14, 20, FontWeight.Medium),
        labelMedium = labelMedium.sized(12, 16, FontWeight.Medium),
        labelSmall = labelSmall.sized(11, 14, FontWeight.Medium),
    )
}

private fun TextStyle.sized(size: Int, line: Int, weight: FontWeight) =
    copy(fontSize = size.sp, lineHeight = line.sp, fontWeight = weight, letterSpacing = 0.sp)

/** 大号数字：主页和"我"页的关注、粉丝、鸡腿这些统计 */
val Typography.number: TextStyle get() = titleLarge.copy(lineHeight = 22.sp)

/** 楼层上的小角标 */
internal val Typography.badge: TextStyle get() = labelSmall.copy(fontSize = 10.sp, lineHeight = 11.sp, fontWeight = FontWeight.SemiBold)

/** 大按钮上的字 */
internal val Typography.largeButton: TextStyle get() = labelLarge.copy(fontSize = 16.sp, lineHeight = 22.sp)

/** 比正文小一号的正文 */
val Typography.compactBody: TextStyle get() = bodyMedium.copy(fontSize = 13.sp, lineHeight = 19.sp)

/** 代码块里的代码 */
val Typography.code: TextStyle get() = bodyMedium.copy(fontFamily = FontFamily.Monospace, fontSize = 13.sp, lineHeight = 19.5.sp)

/** 楼层下面的签名：比正文小，12 号，行高留松一点，两行刚好是网页签名的高度 */
val Typography.signature: TextStyle get() = bodySmall.copy(lineHeight = 18.sp)

/** 精品帖标题旁印章上的"精品" */
val Typography.seal: TextStyle get() = titleSmall.copy(fontSize = 15.sp, lineHeight = 18.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 1.sp)

/** app 的名字 SeekX，登录页标志下面 */
val Typography.brandName: TextStyle get() = headlineSmall.copy(fontSize = 28.sp, lineHeight = 34.sp, fontWeight = FontWeight.Bold, letterSpacing = (-0.3).sp)

/** 金额的大数字：输入金额、收款码上的数额、鸡腿和星辰记录最上面的数 */
val Typography.amount: TextStyle get() = headlineSmall.copy(fontSize = 28.sp, lineHeight = 34.sp)

/** app 的主题：跟随系统的浅色和深色模式，颜色是固定的品牌色；选中文字时弹出 app 自己的按钮条，按下效果用 [Highlight]、[ButtonPress]、[PlainPress]，滚到头时照苹果回弹（[BounceOverscrollFactory]） */
@Composable
fun SeekXTheme(content: @Composable () -> Unit) {
    val scheme = if (isSystemInDarkTheme()) DARK_COLORS else LIGHT_COLORS
    MaterialTheme(colorScheme = scheme, typography = TYPOGRAPHY) {
        CompositionLocalProvider(
            LocalIndication provides Highlight,
            LocalOverscrollFactory provides BounceOverscrollFactory(LocalDensity.current),
        ) { ProvideTextMenu(content) }
    }
}
