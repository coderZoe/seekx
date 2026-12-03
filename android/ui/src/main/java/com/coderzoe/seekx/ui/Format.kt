package com.coderzoe.seekx.ui

import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

private val DATE = DateTimeFormatter.ofPattern("yyyy-MM-dd")
private val CLOCK = DateTimeFormatter.ofPattern("HH:mm")
private val MONTH_DAY = DateTimeFormatter.ofPattern("M月d日")
private val YEAR_MONTH_DAY = DateTimeFormatter.ofPattern("yyyy年M月d日")

/** 这个时间在手机现在所在的时区是几点几分。每次都取现在的时区，app 开着时换了时区，日子和钟点也一致 */
private fun local(time: Instant) = time.atZone(ZoneId.systemDefault())

/** 这个时间在手机所在时区是哪一天，按天分组用 */
fun localDay(time: Instant): LocalDate = local(time).toLocalDate()

/** 称呼一个人：知道名字时用名字，不知道时用 uid */
fun nameOrUid(name: String?, uid: Long?): String = name ?: uid?.let { "uid $it" }.orEmpty()

/** 按天分组时一组的标题：今天、昨天、今年的写几月几日，更早的带上年份 */
fun dayTitle(day: LocalDate, today: LocalDate = LocalDate.now()): String = when {
    day == today -> "今天"
    day == today.minusDays(1) -> "昨天"
    day.year == today.year -> MONTH_DAY.format(day)
    else -> YEAR_MONTH_DAY.format(day)
}

/** 对话里隔一段时间写一次的时间：今天的只写几点几分，别的日子前面加上哪天 */
fun dayClockTime(time: Instant, today: LocalDate = LocalDate.now()): String {
    val day = localDay(time)
    return if (day == today) clockTime(time) else "${dayTitle(day, today)} ${clockTime(time)}"
}

/** 几点几分，时和分都是两位数 */
fun clockTime(time: Instant): String = CLOCK.format(local(time))

/** 相对时间，超过 30 天显示日期 */
fun relativeTime(time: Instant?, now: Instant = Instant.now()): String {
    time ?: return ""
    val seconds = Duration.between(time, now).seconds
    return when {
        seconds < 60 -> "刚刚"
        seconds < 3600 -> "${seconds / 60} 分钟前"
        seconds < 86_400 -> "${seconds / 3600} 小时前"
        seconds < 30 * 86_400 -> "${seconds / 86_400} 天前"
        else -> DATE.format(local(time))
    }
}

/** 计数，一万以上显示为"x.x万" */
fun compactCount(count: Int?): String = when {
    count == null -> "-"
    count < 10_000 -> "$count"
    else -> String.format(Locale.ROOT, "%.1f万", count / 10_000.0)
}
