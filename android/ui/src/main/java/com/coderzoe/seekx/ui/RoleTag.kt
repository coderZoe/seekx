package com.coderzoe.seekx.ui

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Role
import com.coderzoe.seekx.core.RoleKind

private val MARK_GAP = 2.dp

/** 自成一排时标签之间隔多远 */
private val ROLE_GAP = 6.dp

private val WARNING_ROLES = setOf(RoleKind.Fraud, RoleKind.Banned, RoleKind.Suspend)

/** 提醒别人小心的身份：骗子、封禁、禁言 */
private val Role.warns: Boolean get() = kind in WARNING_ROLES

/** 一个人的身份标签，提醒别人小心的（[warns]）排最前面，其余照站点给的顺序，放进调用处的那一行 */
@Composable
fun RoleMarks(roles: List<Role>, size: TagSize = TagSize.Regular, onDark: Boolean = false) {
    roles.sortedByDescending { it.warns }.forEach { RoleTag(it, size, onDark) }
}

/** 身份标签自成一排，放不下时左右滑、超出去的直接切断；用户卡片、用户主页用它 */
@Composable
fun RoleTags(roles: List<Role>, modifier: Modifier = Modifier, onDark: Boolean = false) {
    Row(
        modifier.horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(ROLE_GAP),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        RoleMarks(roles, onDark = onDark)
    }
}
private const val MARK_SCALE = 1.15f

/** 站点给的身份称号，颜色照网页；onDark 为 true 时放在不管深浅模式都是深色的底上 */
@Composable
private fun RoleTag(role: Role, size: TagSize = TagSize.Regular, onDark: Boolean = false) {
    val look = MaterialTheme.colorScheme.roleLook(role.kind, onDark)
    val style = size.textStyle
    Row(
        Modifier.tagBackground(look.background, size, look.pill),
        horizontalArrangement = Arrangement.spacedBy(MARK_GAP),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        look.mark?.let { Text(it.symbol, style = style.copy(fontSize = style.fontSize * MARK_SCALE), color = it.color, maxLines = 1) }
        Text(role.text, style = style, color = look.content, maxLines = 1)
    }
}
