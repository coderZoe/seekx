package com.coderzoe.seekx

import android.app.Application
import coil3.ImageLoader
import coil3.PlatformContext
import coil3.SingletonImageLoader
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.feature.account.AppUpdates
import com.coderzoe.seekx.feature.messages.MessageNotifications
import kotlinx.coroutines.MainScope

/** app 的进程：论坛数据、系统通知和检查更新各一份；系统在后台启动 app 做后台查看时也从这里开始 */
class App : Application(), SingletonImageLoader.Factory, MessageNotifications.Owner {
    val forum by lazy { Forum(this) }

    override val messageNotifications by lazy { MessageNotifications(this, forum) }

    val appUpdates by lazy { AppUpdates(this) }

    override fun onCreate() {
        super.onCreate()
        messageNotifications.start(MainScope())
    }

    override fun newImageLoader(context: PlatformContext): ImageLoader = forum.imageLoader(context)
}
