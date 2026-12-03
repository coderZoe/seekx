package com.coderzoe.seekx.ui

import androidx.compose.ui.unit.dp

/* ui 的可调参数 */

/**
 * 选日期时间的面板（[DateTimePanel]）能选的日子：从打开时的日子往前一年、往后三年。
 * 抽奖的开奖时间一般就在几天、几周以后，三年够用；往前留一年是因为网页也能选过去的时间，滚轮又不能是无限长
 */
internal const val DATE_PICKER_DAYS_BEFORE = 365L
internal const val DATE_PICKER_DAYS_AFTER = 3 * 365L

/**
 * 一页页取的列表，离末尾还剩几项的行出现在屏幕上时去取下一页。首页一屏大约 8 张帖子卡片，剩 10 项时还有一屏多，
 * 正常滑动速度下滑到底之前下一页已经到了；一页只有十几条的列表（主页的评论）第一屏就露出了这几项，打开时就接着取第二页
 */
internal const val PAGED_LIST_PRELOAD = 10

/** 拖选字的把手时，手指要越过当前这一行多少才换到相邻那行，按行高算：半个行高，手指上下抖一点不会在两行之间来回跳 */
internal const val SELECTION_LINE_HYSTERESIS = 0.5f

/** 页面切换和从底部升起的一层的动画时长：0.28 秒，比系统默认的页面切换快一点，连着点进点出时不拖沓 */
const val PAGE_TRANSITION_MS = 280

/** 提示留在屏幕上的时间：一句话 2.5 秒读得完；带"撤销"的留 4 秒，给人反应过来再点 */
internal const val TOAST_MS = 2_500L
internal const val TOAST_UNDO_MS = 4_000L

/** 左滑时拉过这一项宽度的多少，松手就执行操作：一半。不到一半松手只露出操作，过了一半是明确要做 */
internal const val SWIPE_COMMIT_FRACTION = 0.5f

/** 左滑松手时快过这个速度（每秒）算甩，按甩的方向露出操作或合上：和组件库拖动组件（AnchoredDraggable）默认的甩动速度一样 */
internal val SWIPE_FLING_VELOCITY = 125.dp
