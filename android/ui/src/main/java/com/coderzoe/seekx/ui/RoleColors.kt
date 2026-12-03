package com.coderzoe.seekx.ui

import androidx.compose.material3.ColorScheme
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.center
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.LinearGradientShader
import androidx.compose.ui.graphics.Shader
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.SolidColor
import com.coderzoe.seekx.core.RoleKind
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

/* 身份标签的配色，照网页的样式表 */

/** 一种身份标签的样子：底是纯色或渐变，content 是字的颜色，pill 是两头半圆的胶囊形，mark 是字前面的符号 */
internal class RoleLook(val background: Brush, val content: Color, val pill: Boolean = false, val mark: Mark? = null)

/** 标签字前面的符号和它的颜色 */
internal class Mark(val symbol: String, val color: Color)

/** 每种身份的样子：浅色模式照网页的样式表，深色模式和深色底上色相不变、看不清的调亮或反过来；处罚类的是淡红底红字，没有专门颜色的是中性的标签 */
internal fun ColorScheme.roleLook(kind: RoleKind?, onDark: Boolean): RoleLook {
    val darkBehind = onDark || !isLight
    return when (kind) {
        null -> if (onDark) RoleLook(SolidColor(tileOnDark), contentOnDark) else RoleLook(SolidColor(secondaryContainer), onSecondaryContainer)
        RoleKind.Owner -> if (darkBehind) OWNER_ON_DARK else OWNER
        RoleKind.Admin -> ADMIN
        RoleKind.Developer -> DEVELOPER
        RoleKind.Provider, RoleKind.AiService, RoleKind.IspService -> if (onDark || isLight) PROVIDER else PROVIDER_DARK
        RoleKind.Agency -> AGENCY
        RoleKind.Partner -> PARTNER
        RoleKind.ChannelOwner, RoleKind.BlogOwner -> CHANNEL_OWNER
        RoleKind.Arrange -> ARRANGE
        RoleKind.Recycler -> if (darkBehind) RECYCLER_ON_DARK else RECYCLER
        RoleKind.Fraud, RoleKind.Banned, RoleKind.Suspend ->
            if (onDark) RoleLook(SolidColor(destructiveTileOnDark), destructive)
            else RoleLook(SolidColor(accentTile(redAccent)), redAccent)
    }
}

private fun solid(background: Long, content: Long) = RoleLook(SolidColor(Color(background)), Color(content))

/** 和网页的 linear-gradient 一样的渐变：degrees 是 CSS 里的角度，0 度朝上、顺时针转，渐变线的长度按 CSS 的算法取 */
private fun cssGradient(degrees: Float, vararg stops: Pair<Float, Color>): Brush = object : ShaderBrush() {
    override fun createShader(size: Size): Shader {
        val angle = Math.toRadians(degrees.toDouble())
        val direction = Offset(sin(angle).toFloat(), -cos(angle).toFloat())
        val half = (abs(size.width * direction.x) + abs(size.height * direction.y)) / 2
        return LinearGradientShader(
            from = size.center - direction * half,
            to = size.center + direction * half,
            colors = stops.map { it.second },
            colorStops = stops.map { it.first },
        )
    }
}

/** 服主：网页上是黑底白字 */
private val OWNER = solid(0xFF222222, 0xFFFAFAFA)

/** 服主在深色底上：黑底看不出来，反过来用浅底深字 */
private val OWNER_ON_DARK = solid(0xFFE6E1E9, 0xFF1C1B1F)

private val ADMIN = solid(0xFF2EA44F, 0xFFFAFAFA)
private val DEVELOPER = RoleLook(cssGradient(45f, 0f to Color(0xFFEF00FF), 1f to Color(0xFF001FFF)), Color(0xFFFAFAFA))

/** 商家、AI 服务、运营商：网页上是浅橙底深橙字 */
private val PROVIDER = solid(0xFFFBD38D, 0xFFC05621)

/** 商家这几种在深色模式的页面上：浅橙底太亮，换成深橙褐底、浅橙字。主页头部的底带颜色，仍用网页的颜色 */
private val PROVIDER_DARK = solid(0xFF4A3519, 0xFFFBD38D)

private val AGENCY = solid(0xFFBB551D, 0xFFFFFFFF)
private val PARTNER = solid(0xFF338FC6, 0xFFFFFFFF)

/** 频道主、博主 */
private val CHANNEL_OWNER = solid(0xFF00A7FF, 0xFFFFFFFF)

private val ARRANGE = RoleLook(
    cssGradient(43f, 0f to Color(0xFF4158D0), 0.46f to Color(0xFFC850C0), 1f to Color(0xFFFFCC70)),
    Color(0xFFFFFFFF),
)

/** 回收：网页上是墨绿渐变的胶囊，字前面有一个亮绿的回收符号。符号后面加 FE0E，按文字画，颜色才生效 */
private val RECYCLE_MARK = Mark("♻︎", Color(0xFF76FF03).copy(alpha = 0.7f))
private val RECYCLER = RoleLook(
    cssGradient(135f, 0f to Color(0xFF3E4E3E), 1f to Color(0xFF2F3A2F)),
    Color(0xFFFFFFFF),
    pill = true,
    mark = RECYCLE_MARK,
)

/** 回收在深色底上：墨绿调亮一些 */
private val RECYCLER_ON_DARK = RoleLook(
    cssGradient(135f, 0f to Color(0xFF5A705A), 1f to Color(0xFF465746)),
    Color(0xFFFFFFFF),
    pill = true,
    mark = RECYCLE_MARK,
)
