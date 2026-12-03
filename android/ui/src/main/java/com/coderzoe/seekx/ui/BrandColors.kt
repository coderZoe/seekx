package com.coderzoe.seekx.ui

import androidx.compose.material3.ColorScheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.ui.graphics.Color

/* app 的品牌色：深蓝的主色配带一点蓝紫的灰，浅色深色各一套，iOS 版也用这一套 */

private val PRIMARY_FIXED = Color(0xFFD3E4FF)
private val PRIMARY_FIXED_DIM = Color(0xFFA3C9FE)
private val ON_PRIMARY_FIXED = Color(0xFF001C38)
private val ON_PRIMARY_FIXED_VARIANT = Color(0xFF1E4876)
private val SECONDARY_FIXED = Color(0xFFD7E3F8)
private val SECONDARY_FIXED_DIM = Color(0xFFBBC7DB)
private val ON_SECONDARY_FIXED = Color(0xFF111C2B)
private val ON_SECONDARY_FIXED_VARIANT = Color(0xFF3C4758)
private val TERTIARY_FIXED = Color(0xFFF5D9FF)
private val TERTIARY_FIXED_DIM = Color(0xFFD8BDE3)
private val ON_TERTIARY_FIXED = Color(0xFF261431)
private val ON_TERTIARY_FIXED_VARIANT = Color(0xFF543F5E)

/** 浅色模式 */
internal val LIGHT_COLORS: ColorScheme = lightColorScheme(
    primary = Color(0xFF39608F),
    onPrimary = Color(0xFFFFFFFF),
    primaryContainer = Color(0xFFD3E4FF),
    onPrimaryContainer = Color(0xFF001C38),
    inversePrimary = Color(0xFFA3C9FE),
    secondary = Color(0xFF545F70),
    onSecondary = Color(0xFFFFFFFF),
    secondaryContainer = Color(0xFFD7E3F8),
    onSecondaryContainer = Color(0xFF111C2B),
    tertiary = Color(0xFF6C5677),
    onTertiary = Color(0xFFFFFFFF),
    tertiaryContainer = Color(0xFFF5D9FF),
    onTertiaryContainer = Color(0xFF261431),
    background = Color(0xFFF8F9FF),
    onBackground = Color(0xFF191C20),
    surface = Color(0xFFF8F9FF),
    onSurface = Color(0xFF191C20),
    surfaceVariant = Color(0xFFDFE2EB),
    onSurfaceVariant = Color(0xFF43474E),
    surfaceTint = Color(0xFF39608F),
    inverseSurface = Color(0xFF111418),
    inverseOnSurface = Color(0xFFE1E2E8),
    error = Color(0xFFB3261E),
    onError = Color(0xFFFFFFFF),
    errorContainer = Color(0xFFF9DEDC),
    onErrorContainer = Color(0xFF410E0B),
    outline = Color(0xFF71757D),
    outlineVariant = Color(0xFFC3C6CF),
    scrim = Color(0xFF000000),
    surfaceBright = Color(0xFFF8F9FF),
    surfaceContainer = Color(0xFFECEDF4),
    surfaceContainerHigh = Color(0xFFE7E8EE),
    surfaceContainerHighest = Color(0xFFE1E2E8),
    surfaceContainerLow = Color(0xFFF2F3FA),
    surfaceContainerLowest = Color(0xFFFFFFFF),
    surfaceDim = Color(0xFFD8DAE0),
    primaryFixed = PRIMARY_FIXED,
    primaryFixedDim = PRIMARY_FIXED_DIM,
    onPrimaryFixed = ON_PRIMARY_FIXED,
    onPrimaryFixedVariant = ON_PRIMARY_FIXED_VARIANT,
    secondaryFixed = SECONDARY_FIXED,
    secondaryFixedDim = SECONDARY_FIXED_DIM,
    onSecondaryFixed = ON_SECONDARY_FIXED,
    onSecondaryFixedVariant = ON_SECONDARY_FIXED_VARIANT,
    tertiaryFixed = TERTIARY_FIXED,
    tertiaryFixedDim = TERTIARY_FIXED_DIM,
    onTertiaryFixed = ON_TERTIARY_FIXED,
    onTertiaryFixedVariant = ON_TERTIARY_FIXED_VARIANT,
)

/** 深色模式 */
internal val DARK_COLORS: ColorScheme = darkColorScheme(
    primary = Color(0xFFA3C9FE),
    onPrimary = Color(0xFF00315B),
    primaryContainer = Color(0xFF1E4876),
    onPrimaryContainer = Color(0xFFD3E4FF),
    inversePrimary = Color(0xFF39608F),
    secondary = Color(0xFFBBC7DB),
    onSecondary = Color(0xFF263141),
    secondaryContainer = Color(0xFF3C4758),
    onSecondaryContainer = Color(0xFFD7E3F8),
    tertiary = Color(0xFFD8BDE3),
    onTertiary = Color(0xFF3C2947),
    tertiaryContainer = Color(0xFF543F5E),
    onTertiaryContainer = Color(0xFFF5D9FF),
    background = Color(0xFF111418),
    onBackground = Color(0xFFE1E2E8),
    surface = Color(0xFF111418),
    onSurface = Color(0xFFE1E2E8),
    surfaceVariant = Color(0xFF43474E),
    onSurfaceVariant = Color(0xFFC3C6CF),
    surfaceTint = Color(0xFFA3C9FE),
    inverseSurface = Color(0xFFF8F9FF),
    inverseOnSurface = Color(0xFF191C20),
    error = Color(0xFFF2B8B5),
    onError = Color(0xFF601410),
    errorContainer = Color(0xFF8C1D18),
    onErrorContainer = Color(0xFFF9DEDC),
    outline = Color(0xFF8D9199),
    outlineVariant = Color(0xFF43474E),
    scrim = Color(0xFF000000),
    surfaceBright = Color(0xFF37393E),
    surfaceContainer = Color(0xFF1D2024),
    surfaceContainerHigh = Color(0xFF272A2F),
    surfaceContainerHighest = Color(0xFF32353A),
    surfaceContainerLow = Color(0xFF191C20),
    surfaceContainerLowest = Color(0xFF0C0E13),
    surfaceDim = Color(0xFF111418),
    primaryFixed = PRIMARY_FIXED,
    primaryFixedDim = PRIMARY_FIXED_DIM,
    onPrimaryFixed = ON_PRIMARY_FIXED,
    onPrimaryFixedVariant = ON_PRIMARY_FIXED_VARIANT,
    secondaryFixed = SECONDARY_FIXED,
    secondaryFixedDim = SECONDARY_FIXED_DIM,
    onSecondaryFixed = ON_SECONDARY_FIXED,
    onSecondaryFixedVariant = ON_SECONDARY_FIXED_VARIANT,
    tertiaryFixed = TERTIARY_FIXED,
    tertiaryFixedDim = TERTIARY_FIXED_DIM,
    onTertiaryFixed = ON_TERTIARY_FIXED,
    onTertiaryFixedVariant = ON_TERTIARY_FIXED_VARIANT,
)
