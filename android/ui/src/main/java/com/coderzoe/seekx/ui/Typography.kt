package com.coderzoe.seekx.ui

import androidx.compose.material3.Typography
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

/** 字号表，每种用途一个字号，中文不加字间距：headlineSmall 帖子标题和名字，titleLarge 顶栏标题，titleMedium 列表里的帖子标题和小标题，titleSmall 人名，bodyLarge 输入框，bodyMedium 正文，bodySmall 时间、计数、说明，labelLarge 按钮，labelMedium 小按钮，labelSmall 标签、楼层号 */
internal val TYPOGRAPHY = Typography().run {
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
