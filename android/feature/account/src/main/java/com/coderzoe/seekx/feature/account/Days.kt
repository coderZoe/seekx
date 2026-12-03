package com.coderzoe.seekx.feature.account

import com.coderzoe.seekx.ui.localDay
import java.time.Instant
import java.time.LocalDate

/** 同一天的一组，date 为 null 时这一组都没有时间 */
internal class Day<T>(val date: LocalDate?, val items: List<T>)

/** 按手机所在时区的日子把挨着的分到一组，没有时间的跟着前一条。列表要已经按时间排好 */
internal fun <T> groupByDay(items: List<T>, timeOf: (T) -> Instant?): List<Day<T>> {
    val days = mutableListOf<Day<T>>()
    var date: LocalDate? = null
    var current = mutableListOf<T>()
    items.forEach { item ->
        val day = timeOf(item)?.let(::localDay) ?: date
        if (current.isNotEmpty() && day != date) {
            days += Day(date, current)
            current = mutableListOf()
        }
        date = day
        current += item
    }
    if (current.isNotEmpty()) days += Day(date, current)
    return days
}
