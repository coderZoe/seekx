package com.coderzoe.seekx.feature.messages

import java.time.Duration

/* 消息模块的可调参数 */

/** 对话里和上一条隔了这么久的消息上面写一次时间，连着聊的几条不重复写。和小红书一样按 5 分钟算 */
internal val CHAT_TIME_GAP: Duration = Duration.ofMinutes(5)

/** 后台多久查一次新消息。系统定时任务最短就是 15 分钟（JobInfo.getMinPeriodMillis），手机省电时系统会推得更久 */
internal val BACKGROUND_CHECK: Duration = Duration.ofMinutes(15)

/** 一条系统通知展开后最多列几条消息，再多写"还有 N 条"。安卓展开的通知最多也只显示 5 到 7 行 */
internal const val NOTIFICATION_LINES = 5
