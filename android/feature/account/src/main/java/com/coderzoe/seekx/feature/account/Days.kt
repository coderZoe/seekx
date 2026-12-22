package com.coderzoe.seekx.feature.account

import com.coderzoe.seekx.ui.localDay
import java.time.Instant
import java.time.LocalDate

/** 同一天的一组，date 为 null 时这一组都没有时间 */
internal class Day<T>(val date: LocalDate?, val items: List<T>)

/** 按手机所在时区的日子分组，没有时间的跟着前一条。一天只有一组：手机的时间往回调过时，同一天的记录不一定挨着 */
internal fun <T> groupByDay(items: List<T>, timeOf: (T) -> Instant?): List<Day<T>> {
    var date: LocalDate? = null
    return items.groupBy { item -> timeOf(item)?.let(::localDay)?.also { date = it } ?: date }.map { (day, records) -> Day(day, records) }
}
