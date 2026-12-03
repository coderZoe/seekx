package com.coderzoe.seekx.core

import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** 网页在中文环境下写时间的样子（浏览器的 toLocaleString），引用里的发布时间、管理记录的时间都照它 */
internal object SiteTime {
    private val FORMAT = DateTimeFormatter.ofPattern("yyyy/M/d HH:mm:ss")

    fun text(time: Instant, zone: ZoneId): String = FORMAT.format(time.atZone(zone))
}
