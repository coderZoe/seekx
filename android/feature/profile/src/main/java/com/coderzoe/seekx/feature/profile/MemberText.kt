package com.coderzoe.seekx.feature.profile

import com.coderzoe.seekx.core.Member
import java.time.Duration
import java.time.Instant

/** "加入 N 天"，和网页的加入天数一样，注册当天算第 1 天。站点没给注册时间时为 null */
internal fun joinedText(member: Member, now: Instant = Instant.now()): String? {
    val joined = member.joinedAt ?: return null
    return "加入 ${Duration.between(joined, now).toDays() + 1} 天"
}
