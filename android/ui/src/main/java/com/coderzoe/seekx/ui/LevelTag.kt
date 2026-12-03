package com.coderzoe.seekx.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/** 等级标签，每一级一种颜色（[levelAccent]）：solid 为 true 时是实心白字，否则是淡底彩字，onDark 为 true 时放在不管深浅模式都是深色的底上 */
@Composable
fun LevelTag(level: Int, size: TagSize = TagSize.Regular, solid: Boolean = false, onDark: Boolean = false) {
    val scheme = MaterialTheme.colorScheme
    if (solid) {
        Tag("Lv $level", color = scheme.onAccent, background = scheme.levelAccent(level), size = size)
    } else {
        Tag("Lv $level", color = scheme.onLevelTile(level, onDark), background = scheme.levelTile(level, onDark), size = size)
    }
}

/** 等级进度条，颜色和这一级的等级标签一样 */
@Composable
fun LevelBar(level: Int, fraction: Float, modifier: Modifier = Modifier) {
    ProgressBar(fraction, modifier, color = MaterialTheme.colorScheme.levelAccent(level))
}
