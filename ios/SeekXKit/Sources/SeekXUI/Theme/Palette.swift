import UIKit

/// app 自己定的固定颜色，每个写明用在哪；主题（`Theme`）按用途从这里取，界面只用主题里的名字。品牌色见 `Tones`
nonisolated enum Palette {
    /// 红：删除、屏蔽、报错，浅色深色模式和深色底上都用它，也是"屏蔽"图标、等级 6 和签到第一名的颜色
    static let red = UIColor(rgb: 0xFF3B30)

    /// 未读数角标和小红点，浅色深色一样
    static let unreadRed = UIColor(rgb: 0xE5484D)

    /// 自己点过的表态按钮，照网页的红
    static let reactedRed = UIColor(rgb: 0xE53935)

    /// 帖子"只读"标记的字和细框，浅色模式；深色模式用 `coral`
    static let readOnly = UIColor(rgb: 0xC71E1E)

    /// 精品帖标题旁的印章，带一点透明，浅色模式
    static let sealLight = UIColor(argb: 0xC7D4_502F)

    /// 精品帖标题旁的印章，带一点透明，深色模式
    static let sealDark = UIColor(argb: 0xC7F0_795A)

    /// 深色提示胶囊（浅色模式）上没做成的图标
    static let toastFailedOnDark = UIColor(rgb: 0xFFAB8F)

    /// 浅色提示胶囊（深色模式）上没做成的图标
    static let toastFailedOnLight = UIColor(rgb: 0xC4512E)

    /// 珊瑚红："赞和鸡腿"入口的图标，深色模式的"只读"标记
    static let coral = UIColor(rgb: 0xF06B6A)

    /// 橙红：等级 5、签到第二名、热门
    static let tangerine = UIColor(rgb: 0xF7742A)

    /// 橙：收藏、鸡腿记录的图标，等级 4，签到第三名
    static let amber = UIColor(rgb: 0xFF9500)

    /// 金：精品的钻石和淡底，签到横幅的淡底
    static let gold = UIColor(rgb: 0xF2A91B)

    /// 金色淡底上的字，浅色模式
    static let goldTextLight = UIColor(rgb: 0x9A6100)

    /// 金色淡底上的字，深色模式
    static let goldTextDark = UIColor(rgb: 0xFFC65C)

    /// 提醒注意的淡黄底，浅色模式
    static let cautionTileLight = UIColor(rgb: 0xFBF3E4)

    /// 提醒注意的暗黄底，深色模式
    static let cautionTileDark = UIColor(rgb: 0x2E2617)

    /// 提醒注意的深黄字，浅色模式
    static let cautionTextLight = UIColor(rgb: 0x8A5A00)

    /// 提醒注意的浅黄字，深色模式
    static let cautionTextDark = UIColor(rgb: 0xE5B35C)

    /// 合作商家标志垫，照网页第一排格子取的黄色，浅色深色一样
    static let logoTile = UIColor(rgb: 0xE5C05B)

    /// 绿：两步验证开着，等级 1
    static let green = UIColor(rgb: 0x34C759)

    /// 得到的鸡腿、能用的邀请码、做成了的绿字，浅色模式
    static let gainedLight = UIColor(rgb: 0x2F9E44)

    /// 得到的鸡腿、能用的邀请码、做成了的绿字，深色模式
    static let gainedDark = UIColor(rgb: 0x63D07A)

    /// 薄荷绿："评论和@"入口的图标
    static let mint = UIColor(rgb: 0x4FCB9B)

    /// 青：账号与安全的图标，等级 2
    static let teal = UIColor(rgb: 0x30B0C7)

    /// 蓝：快捷功能、"关注的人"入口的图标，等级 3
    static let blue = UIColor(rgb: 0x5B95F0)

    /// 靛：通用设置、外观的图标
    static let indigo = UIColor(rgb: 0x5856D6)

    /// 紫：浏览历史的图标
    static let purple = UIColor(rgb: 0xAF52DE)

    /// 签名里的链接，浅色模式
    static let signatureLinkLight = UIColor(rgb: 0x7890B2)

    /// 签名里的链接，深色模式
    static let signatureLinkDark = UIColor(rgb: 0x6A84A8)

    /// 灰：清空缓存的图标、两步验证没开，等级 0
    static let grey = UIColor(rgb: 0x8E8E93)

    /// 深灰："关于"的图标
    static let slate = UIColor(rgb: 0x636366)

    /// 列表里看过的帖子标题，浅色模式
    static let visitedLight = UIColor(rgb: 0xA3A1AB)

    /// 列表里看过的帖子标题，深色模式
    static let visitedDark = UIColor(rgb: 0x5C5A64)

    /// 楼层下面签名的字，浅色模式
    static let signatureTextLight = UIColor(rgb: 0xA1A5AC)

    /// 楼层下面签名的字，深色模式
    static let signatureTextDark = UIColor(rgb: 0x73777F)

    /// 正文提示块"笔记"，照网页（GitHub 的配色），浅色模式
    static let alertNoteLight = UIColor(rgb: 0x0969DA)

    /// 正文提示块"笔记"，深色模式
    static let alertNoteDark = UIColor(rgb: 0x4493F8)

    /// 正文提示块"提示"，浅色模式
    static let alertTipLight = UIColor(rgb: 0x1A7F37)

    /// 正文提示块"提示"，深色模式
    static let alertTipDark = UIColor(rgb: 0x3FB950)

    /// 正文提示块"重要"，浅色模式
    static let alertImportantLight = UIColor(rgb: 0x8250DF)

    /// 正文提示块"重要"，深色模式
    static let alertImportantDark = UIColor(rgb: 0xAB7DF8)

    /// 正文提示块"注意"，浅色模式
    static let alertWarningLight = UIColor(rgb: 0x9A6700)

    /// 正文提示块"注意"，深色模式
    static let alertWarningDark = UIColor(rgb: 0xD29922)

    /// 正文提示块"警告"，浅色模式
    static let alertCautionLight = UIColor(rgb: 0xCF222E)

    /// 正文提示块"警告"，深色模式
    static let alertCautionDark = UIColor(rgb: 0xF85149)

    /// 代码里的注释，照网页（highlight.js 的 Atom One Light），浅色模式
    static let codeCommentLight = UIColor(rgb: 0xA0A1A7)

    /// 代码里的注释，照网页（Atom One Dark），深色模式
    static let codeCommentDark = UIColor(rgb: 0x5C6370)

    /// 代码里的关键字，浅色模式
    static let codeKeywordLight = UIColor(rgb: 0xA626A4)

    /// 代码里的关键字，深色模式
    static let codeKeywordDark = UIColor(rgb: 0xC678DD)

    /// 代码里的标签名、章节标题、删掉的行，浅色模式
    static let codeTagLight = UIColor(rgb: 0xE45649)

    /// 代码里的标签名、章节标题、删掉的行，深色模式
    static let codeTagDark = UIColor(rgb: 0xE06C75)

    /// 代码里 true、null 这类字面量，浅色模式
    static let codeLiteralLight = UIColor(rgb: 0x0184BB)

    /// 代码里 true、null 这类字面量，深色模式
    static let codeLiteralDark = UIColor(rgb: 0x56B6C2)

    /// 代码里的字符串，浅色模式
    static let codeStringLight = UIColor(rgb: 0x50A14F)

    /// 代码里的字符串，深色模式
    static let codeStringDark = UIColor(rgb: 0x98C379)

    /// 代码里的键名、变量、类型、数字，浅色模式
    static let codeVariableLight = UIColor(rgb: 0x986801)

    /// 代码里的键名、变量、类型、数字，深色模式
    static let codeVariableDark = UIColor(rgb: 0xD19A66)

    /// 代码里的函数名、列表符号、链接，浅色模式
    static let codeTitleLight = UIColor(rgb: 0x4078F2)

    /// 代码里的函数名、列表符号、链接，深色模式
    static let codeTitleDark = UIColor(rgb: 0x61AEEE)

    /// 代码里内置的函数和类型、类名，浅色模式
    static let codeBuiltInLight = UIColor(rgb: 0xC18401)

    /// 代码里内置的函数和类型、类名，深色模式
    static let codeBuiltInDark = UIColor(rgb: 0xE6C07B)

    /// SeekX 标志的脸和竹蜻蜓，浅色模式
    static let logoInk = UIColor(rgb: 0x111418)

    /// SeekX 标志的脸和竹蜻蜓，深色模式
    static let logoInkOnDark = UIColor(rgb: 0xECEDF4)

    /// SeekX 标志两边的弧，照站点标志信号弧的灰，浅色模式
    static let logoArc = UIColor(rgb: 0xBFBFBF)

    /// SeekX 标志两边的弧，深色模式：浅色在深色底上淡到四成
    static let logoArcOnDark = UIColor(rgb: 0x696B70)
}

nonisolated extension UIColor {
    /// 不透明的颜色，0xRRGGBB
    convenience init(rgb: UInt32) {
        self.init(argb: 0xFF00_0000 | rgb)
    }

    /// 带透明度的颜色，0xAARRGGBB
    convenience init(argb: UInt32) {
        func channel(_ shift: UInt32) -> CGFloat { CGFloat((argb >> shift) & 0xFF) / 255 }
        self.init(red: channel(16), green: channel(8), blue: channel(0), alpha: channel(24))
    }
}
