package com.coderzoe.seekx.ui

import androidx.compose.ui.graphics.Color

/** app 自己定的固定颜色，每个写明用在哪；主题按用途从这里取，界面只用主题里的名字。品牌色见 [LIGHT_COLORS]、[DARK_COLORS]，照网页的身份标签颜色在 RoleColors.kt */
internal object Palette {
    /** 红：删除、屏蔽、报错，浅色深色模式和深色底上都用它，也是“屏蔽”图标、等级 6 和签到第一名的颜色 */
    val Red = Color(0xFFFF3B30)

    /** 未读数角标和小红点，浅色深色一样 */
    val UnreadRed = Color(0xFFE5484D)

    /** 自己点过的表态按钮，照网页的红 */
    val ReactedRed = Color(0xFFE53935)

    /** 帖子“只读”标记的字和细框，浅色模式；深色模式用 [Coral] */
    val ReadOnly = Color(0xFFC71E1E)

    /** 精品帖标题旁的印章，带一点透明，浅色模式 */
    val SealLight = Color(0xC7D4502F)

    /** 精品帖标题旁的印章，带一点透明，深色模式 */
    val SealDark = Color(0xC7F0795A)

    /** 深色提示胶囊（浅色模式）上没做成的图标 */
    val ToastFailedOnDark = Color(0xFFFFAB8F)

    /** 浅色提示胶囊（深色模式）上没做成的图标 */
    val ToastFailedOnLight = Color(0xFFC4512E)

    /** 珊瑚红：“赞和鸡腿”入口的图标，深色模式的“只读”标记 */
    val Coral = Color(0xFFF06B6A)

    /** 橙红：等级 5、签到第二名、热门 */
    val Tangerine = Color(0xFFF7742A)

    /** 橙：收藏、鸡腿记录的图标，等级 4，签到第三名 */
    val Amber = Color(0xFFFF9500)

    /** 金：精品的钻石和淡底，签到横幅的淡底 */
    val Gold = Color(0xFFF2A91B)

    /** 金色淡底上的字，浅色模式 */
    val GoldTextLight = Color(0xFF9A6100)

    /** 金色淡底上的字，深色模式 */
    val GoldTextDark = Color(0xFFFFC65C)

    /** 提醒注意的淡黄底，浅色模式 */
    val CautionTileLight = Color(0xFFFBF3E4)

    /** 提醒注意的暗黄底，深色模式 */
    val CautionTileDark = Color(0xFF2E2617)

    /** 提醒注意的深黄字，浅色模式 */
    val CautionTextLight = Color(0xFF8A5A00)

    /** 提醒注意的浅黄字，深色模式 */
    val CautionTextDark = Color(0xFFE5B35C)

    /** 合作商家标志垫，照网页第一排格子取的黄色，浅色深色一样 */
    val LogoTile = Color(0xFFE5C05B)

    /** 绿：两步验证开着，等级 1 */
    val Green = Color(0xFF34C759)

    /** 得到的鸡腿、能用的邀请码、做成了的绿字，浅色模式 */
    val GainedLight = Color(0xFF2F9E44)

    /** 得到的鸡腿、能用的邀请码、做成了的绿字，深色模式 */
    val GainedDark = Color(0xFF63D07A)

    /** 薄荷绿：“评论和@”入口的图标 */
    val Mint = Color(0xFF4FCB9B)

    /** 青：账号与安全的图标，等级 2 */
    val Teal = Color(0xFF30B0C7)

    /** 蓝：快捷功能、“关注的人”入口的图标，等级 3 */
    val Blue = Color(0xFF5B95F0)

    /** 靛：通用设置、外观的图标 */
    val Indigo = Color(0xFF5856D6)

    /** 紫：浏览历史的图标 */
    val Purple = Color(0xFFAF52DE)

    /** 签名里的链接，浅色模式 */
    val SignatureLinkLight = Color(0xFF7890B2)

    /** 签名里的链接，深色模式 */
    val SignatureLinkDark = Color(0xFF6A84A8)

    /** 灰：清空缓存的图标、两步验证没开，等级 0 */
    val Grey = Color(0xFF8E8E93)

    /** 深灰：“关于”的图标 */
    val Slate = Color(0xFF636366)

    /** 列表里看过的帖子标题，浅色模式 */
    val VisitedLight = Color(0xFFA3A1AB)

    /** 列表里看过的帖子标题，深色模式 */
    val VisitedDark = Color(0xFF5C5A64)

    /** 楼层下面签名的字，浅色模式 */
    val SignatureTextLight = Color(0xFFA1A5AC)

    /** 楼层下面签名的字，深色模式 */
    val SignatureTextDark = Color(0xFF73777F)

    /** 正文提示块“笔记”，照网页（GitHub 的配色），浅色模式 */
    val AlertNoteLight = Color(0xFF0969DA)

    /** 正文提示块“笔记”，深色模式 */
    val AlertNoteDark = Color(0xFF4493F8)

    /** 正文提示块“提示”，浅色模式 */
    val AlertTipLight = Color(0xFF1A7F37)

    /** 正文提示块“提示”，深色模式 */
    val AlertTipDark = Color(0xFF3FB950)

    /** 正文提示块“重要”，浅色模式 */
    val AlertImportantLight = Color(0xFF8250DF)

    /** 正文提示块“重要”，深色模式 */
    val AlertImportantDark = Color(0xFFAB7DF8)

    /** 正文提示块“注意”，浅色模式 */
    val AlertWarningLight = Color(0xFF9A6700)

    /** 正文提示块“注意”，深色模式 */
    val AlertWarningDark = Color(0xFFD29922)

    /** 正文提示块“警告”，浅色模式 */
    val AlertCautionLight = Color(0xFFCF222E)

    /** 正文提示块“警告”，深色模式 */
    val AlertCautionDark = Color(0xFFF85149)

    /** 代码里的注释，照网页（highlight.js 的 Atom One Light），浅色模式 */
    val CodeCommentLight = Color(0xFFA0A1A7)

    /** 代码里的注释，照网页（Atom One Dark），深色模式 */
    val CodeCommentDark = Color(0xFF5C6370)

    /** 代码里的关键字，浅色模式 */
    val CodeKeywordLight = Color(0xFFA626A4)

    /** 代码里的关键字，深色模式 */
    val CodeKeywordDark = Color(0xFFC678DD)

    /** 代码里的标签名、章节标题、删掉的行，浅色模式 */
    val CodeTagLight = Color(0xFFE45649)

    /** 代码里的标签名、章节标题、删掉的行，深色模式 */
    val CodeTagDark = Color(0xFFE06C75)

    /** 代码里 true、null 这类字面量，浅色模式 */
    val CodeLiteralLight = Color(0xFF0184BB)

    /** 代码里 true、null 这类字面量，深色模式 */
    val CodeLiteralDark = Color(0xFF56B6C2)

    /** 代码里的字符串，浅色模式 */
    val CodeStringLight = Color(0xFF50A14F)

    /** 代码里的字符串，深色模式 */
    val CodeStringDark = Color(0xFF98C379)

    /** 代码里的键名、变量、类型、数字，浅色模式 */
    val CodeVariableLight = Color(0xFF986801)

    /** 代码里的键名、变量、类型、数字，深色模式 */
    val CodeVariableDark = Color(0xFFD19A66)

    /** 代码里的函数名、列表符号、链接，浅色模式 */
    val CodeTitleLight = Color(0xFF4078F2)

    /** 代码里的函数名、列表符号、链接，深色模式 */
    val CodeTitleDark = Color(0xFF61AEEE)

    /** 代码里内置的函数和类型、类名，浅色模式 */
    val CodeBuiltInLight = Color(0xFFC18401)

    /** 代码里内置的函数和类型、类名，深色模式 */
    val CodeBuiltInDark = Color(0xFFE6C07B)

    /** SeekX 标志的脸和竹蜻蜓，浅色模式 */
    val LogoInk = Color(0xFF111418)

    /** SeekX 标志的脸和竹蜻蜓，深色模式 */
    val LogoInkOnDark = Color(0xFFECEDF4)

    /** SeekX 标志两边转动的弧，照站点标志信号弧的灰，浅色模式 */
    val LogoArc = Color(0xFFBFBFBF)

    /** SeekX 标志两边转动的弧，深色模式：浅色在深色底上淡到四成 */
    val LogoArcOnDark = Color(0xFF696B70)
}
