package com.coderzoe.seekx.feature.profile

import androidx.compose.material3.ColorScheme
import androidx.compose.ui.graphics.Color
import com.coderzoe.seekx.ui.ButtonLook
import com.coderzoe.seekx.ui.contentOnDark
import com.coderzoe.seekx.ui.contentOnDarkVariant
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.destructiveTileOnDark
import com.coderzoe.seekx.ui.doneTileOnDark
import com.coderzoe.seekx.ui.onSolidOnDark
import com.coderzoe.seekx.ui.solidOnDark
import com.coderzoe.seekx.ui.tileOnDark
import com.coderzoe.seekx.ui.tonedHeader

/** 用户主页顶部的渐变底色，由头像的主色得到；深浅模式都是深底配白字 */
internal fun ColorScheme.profileHeaderColors(tone: Color?): List<Color> = tonedHeader(tone)

/** 主页顶部底色上的文字和图标 */
internal val ColorScheme.onProfileHeader: Color get() = contentOnDark

/** 主页顶部底色上的次要文字 */
internal val ColorScheme.onProfileHeaderVariant: Color get() = contentOnDarkVariant

/** 主页顶部底色上的小块底 */
internal val ColorScheme.profileHeaderFill: Color get() = tileOnDark

/** 头部上的"已屏蔽"标签：淡红底红字 */
internal val ColorScheme.profileHeaderDangerFill: Color get() = destructiveTileOnDark
internal val ColorScheme.profileHeaderDanger: Color get() = destructive

/** 头部上关注、私信的颜色：关注是浅蓝实心，已关注是更淡的白底、次要文字色，私信是半透明白底白字；还不能点时是半透明白底、次要文字色 */
internal val ColorScheme.profileHeaderActions: ProfileActionLooks
    get() = ProfileActionLooks(
        follow = ButtonLook(solidOnDark, onSolidOnDark, profileHeaderFill, onProfileHeaderVariant),
        followed = ButtonLook(doneTileOnDark, onProfileHeaderVariant, profileHeaderFill, onProfileHeaderVariant),
        message = ButtonLook(profileHeaderFill, onProfileHeader, profileHeaderFill, onProfileHeaderVariant),
    )
