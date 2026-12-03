package com.coderzoe.seekx.data

import android.os.SystemClock
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** 站点的找人和搜帖子共用一个限速：一次只搜一个，上一次的回复到了以后等够 [NodeSeek.SEARCH_INTERVAL_MS] 再发下一次，站点收到的两次之间一定隔够 */
internal class SearchPacing {
    private val lock = Mutex()

    /** 上一次搜索的回复到的时候 */
    private var lastDoneAt = 0L

    suspend fun <T> search(block: suspend () -> T): T = lock.withLock {
        delay(lastDoneAt + NodeSeek.SEARCH_INTERVAL_MS - SystemClock.elapsedRealtime())
        try {
            block()
        } finally {
            lastDoneAt = SystemClock.elapsedRealtime()
        }
    }
}
