package com.coderzoe.seekx.feature.messages

import android.app.job.JobParameters
import android.app.job.JobService
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.cancelChildren
import kotlinx.coroutines.launch

/** 后台查看：系统按时启动它，查一次新消息、发通知，做完告诉系统；系统要它停下（时间到了、断网了）时就不做了，等下一次 */
internal class InboxCheckService : JobService() {
    private val scope = MainScope()

    override fun onStartJob(params: JobParameters): Boolean {
        val notifications = (application as MessageNotifications.Owner).messageNotifications
        scope.launch {
            notifications.checkInBackground()
            jobFinished(params, false)
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        scope.coroutineContext.cancelChildren()
        return false
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }
}
