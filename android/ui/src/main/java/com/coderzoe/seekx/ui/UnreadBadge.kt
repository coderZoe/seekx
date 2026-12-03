package com.coderzoe.seekx.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** 角标最多写到这个数，再多写成"99+" */
private const val MAX_SHOWN = 99

/** 角标最矮的高度 */
private val BADGE_MIN_HEIGHT = 16.dp

/** 角标的高度：至少 [BADGE_MIN_HEIGHT]，字放大时跟着字高 */
@Composable
private fun badgeHeight(): Dp = with(LocalDensity.current) { maxOf(BADGE_MIN_HEIGHT, MaterialTheme.typography.labelSmall.lineHeight.toDp()) }

/** 角标伸出 [WithUnreadBadge] 上沿的高度，是角标高度的一半：放带角标的东西时上方要留出这么多，角标才不会被切掉 */
@Composable
fun unreadBadgeOverhang(): Dp = badgeHeight() / 2

/** 没看过的条数，红色角标：一位数时是个圆，位数多了变长 */
@Composable
fun UnreadBadge(count: Int) {
    val height = badgeHeight()
    Box(
        Modifier.height(height)
            .defaultMinSize(minWidth = height)
            .clip(CircleShape)
            .background(MaterialTheme.colorScheme.unreadMark)
            .padding(horizontal = 4.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = if (count > MAX_SHOWN) "$MAX_SHOWN+" else "$count",
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onUnreadMark,
        )
    }
}

/** 在 content 的右上角标出没看过的条数，没有就不标：一位数的角标圆心压在右上角上，位数多了往右长 */
@Composable
fun WithUnreadBadge(count: Int, content: @Composable () -> Unit) {
    Layout(contents = listOf({ Box { content() } }, { if (count > 0) UnreadBadge(count) })) { (anchor, badge), constraints ->
        val anchorPlaceable = anchor.first().measure(constraints)
        val badgePlaceable = badge.firstOrNull()?.measure(Constraints())
        layout(anchorPlaceable.width, anchorPlaceable.height) {
            anchorPlaceable.placeRelative(0, 0)
            badgePlaceable?.placeRelative(anchorPlaceable.width - badgePlaceable.height / 2, -badgePlaceable.height / 2)
        }
    }
}
