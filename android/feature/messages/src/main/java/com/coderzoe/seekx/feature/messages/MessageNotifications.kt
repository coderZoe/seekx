package com.coderzoe.seekx.feature.messages

import android.Manifest
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.os.Build
import androidx.compose.ui.graphics.toArgb
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import coil3.request.ImageRequest
import coil3.request.SuccessResult
import coil3.request.allowHardware
import coil3.request.transformations
import coil3.toBitmap
import coil3.transform.CircleCropTransformation
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.InboxAlert
import com.coderzoe.seekx.data.InboxKind
import com.coderzoe.seekx.data.NoticeTab
import com.coderzoe.seekx.ui.NotificationAccent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.collectIndexed
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

/** 后台查看在系统定时任务里的编号，app 只有这一个定时任务 */
private const val CHECK_JOB_ID = 1

/** 点开通知时带给 app 的：去哪一种，私信那一个人的 uid 和名字 */
private const val EXTRA_OPEN = "com.coderzoe.seekx.notification.open"
private const val EXTRA_UID = "com.coderzoe.seekx.notification.uid"
private const val EXTRA_NAME = "com.coderzoe.seekx.notification.name"
private const val OPEN_CHAT = "chat"
private const val OPEN_MESSAGES = "messages"

/** 点开系统通知后去哪 */
sealed interface NotificationTarget {
    /** 消息页里的一个通知列表 */
    data class Notices(val tab: NoticeTab) : NotificationTarget

    /** 和某人的对话 */
    data class Chat(val uid: Long, val name: String?) : NotificationTarget

    /** 消息页 */
    data object Messages : NotificationTarget
}

/** 一种消息的通知类别（系统设置里的一项，用户在系统里给它定的提醒方式跟着这个编号走），写死，不跟着代码里的名字变 */
internal val InboxKind.channelId: String
    get() = when (this) {
        InboxKind.Comments -> "comments"
        InboxKind.Chats -> "chats"
        InboxKind.Reactions -> "reactions"
        InboxKind.Following -> "following"
        InboxKind.System -> "system"
    }

/** 一种消息的通知编号：同一种只有一条通知，有新的时换掉；写死，升级前发出的通知升级后照样能换掉 */
private val InboxKind.notificationId: Int
    get() = when (this) {
        InboxKind.Comments -> 1
        InboxKind.Chats -> 2
        InboxKind.Reactions -> 3
        InboxKind.Following -> 4
        InboxKind.System -> 5
    }

/** 第一次建通知类别时的提醒方式：评论和@、私信弹横幅、有声音；赞和鸡腿、关注的人只进通知栏、不响；系统通知不弹横幅、有声音 */
private val InboxKind.importance: Int
    get() = when (this) {
        InboxKind.Comments, InboxKind.Chats -> NotificationManagerCompat.IMPORTANCE_HIGH
        InboxKind.Reactions, InboxKind.Following -> NotificationManagerCompat.IMPORTANCE_LOW
        InboxKind.System -> NotificationManagerCompat.IMPORTANCE_DEFAULT
    }

/**
 * 手机的系统通知：登录着时后台每 [BACKGROUND_CHECK] 左右查一次当前账号的新消息，一种消息一条通知；在 app 里看过的那一种收掉，换账号、退出时全部收掉。
 * 锁屏、横幅、桌面角标、声音由系统按通知类别管，app 只在第一次建类别时定下默认值
 */
class MessageNotifications(private val context: Context, private val forum: Forum) {
    /** app 的 Application 提供它，系统启动后台查看时从这里拿到 */
    interface Owner {
        val messageNotifications: MessageNotifications
    }

    private val manager = NotificationManagerCompat.from(context)
    private val jobs = context.getSystemService(JobScheduler::class.java)

    /** app 启动时调一次：建好通知类别，之后跟着登录的账号排上或取消后台查看，看过的、设置里关掉的那几种收掉通知 */
    fun start(scope: CoroutineScope) {
        manager.createNotificationChannelsCompat(InboxKind.entries.map(::channel))
        scope.launch {
            forum.login.session.map { it.account?.uid }.distinctUntilChanged().collectIndexed { index, uid ->
                if (index > 0) manager.cancelAll()
                if (uid != null) schedule() else jobs.cancel(CHECK_JOB_ID)
            }
        }
        scope.launch {
            forum.inboxAlerts.allRead.collect { kinds -> kinds.forEach { manager.cancel(it.notificationId) } }
        }
        scope.launch {
            forum.settings.mutedKinds.collect { kinds -> kinds.forEach { manager.cancel(it.notificationId) } }
        }
    }

    /** 后台查看运行一次：通知整个被关掉时不查；查到了就照每种消息换掉或收掉通知，有没提醒过的才响，设置里关掉的那几种不发 */
    suspend fun checkInBackground() {
        if (!manager.areNotificationsEnabled()) return
        val alerts = forum.inboxAlerts.check() ?: return
        val contents = forum.notices.contents.value
        val muted = forum.settings.mutedKinds.value
        alerts.forEach { alert ->
            when {
                alert.items.isEmpty() || alert.kind in muted -> manager.cancel(alert.kind.notificationId)
                alert.fresh > 0 -> post(alert, alert.fullContent(contents))
            }
        }
    }

    private suspend fun post(alert: InboxAlert, content: NotificationContent) {
        val avatar = content.avatar?.let { loadAvatar(it) }
        val notification = build(alert.kind, content, avatar)
            .setPublicVersion(build(alert.kind, alert.hiddenContent(), avatar = null).build())
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return
        manager.notify(alert.kind.notificationId, notification)
        forum.inboxAlerts.markAlerted(alert)
    }

    private fun build(kind: InboxKind, content: NotificationContent, avatar: Bitmap?): NotificationCompat.Builder =
        NotificationCompat.Builder(context, kind.channelId)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(NotificationAccent.toArgb())
            .setContentTitle(content.title)
            .setContentText(content.text)
            .setLargeIcon(avatar)
            .setStyle(
                when (val expanded = content.expanded) {
                    is Expanded.Lines -> NotificationCompat.InboxStyle().setBigContentTitle(expanded.title).also { style ->
                        expanded.lines.forEach(style::addLine)
                        if (expanded.more > 0) style.addLine("还有 ${expanded.more} 条")
                    }
                    is Expanded.Text -> NotificationCompat.BigTextStyle().bigText(expanded.text)
                    null -> null
                },
            )
            .setNumber(content.count)
            .setShowWhen(content.time != null)
            .apply { content.time?.let { setWhen(it.toEpochMilli()) } }
            .setCategory(if (kind == InboxKind.Chats) NotificationCompat.CATEGORY_MESSAGE else NotificationCompat.CATEGORY_SOCIAL)
            .setAutoCancel(true)
            .setContentIntent(open(kind, content.target))

    /** 点开通知：把 app 带到前面，已经开着时交给开着的那一页，不另开一份 */
    private fun open(kind: InboxKind, target: NotificationTarget): PendingIntent {
        val intent = checkNotNull(context.packageManager.getLaunchIntentForPackage(context.packageName)) { "app 没有启动页" }
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        when (target) {
            is NotificationTarget.Notices -> intent.putExtra(EXTRA_OPEN, target.tab.name)
            is NotificationTarget.Chat -> intent.putExtra(EXTRA_OPEN, OPEN_CHAT).putExtra(EXTRA_UID, target.uid).putExtra(EXTRA_NAME, target.name)
            NotificationTarget.Messages -> intent.putExtra(EXTRA_OPEN, OPEN_MESSAGES)
        }
        return PendingIntent.getActivity(context, kind.notificationId, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    /** 通知右边的头像，裁成圆的；取不到时没有 */
    private suspend fun loadAvatar(uid: Long): Bitmap? {
        val size = context.resources.getDimensionPixelSize(android.R.dimen.notification_large_icon_width)
        val request = ImageRequest.Builder(context)
            .data(NodeSeek.avatarUrl(uid))
            .size(size)
            .transformations(CircleCropTransformation())
            .allowHardware(false)
            .build()
        return (forum.imageLoader(context).execute(request) as? SuccessResult)?.image?.toBitmap()
    }

    /** 后台查看还没排上（或者间隔改过）时排上：要联网，手机重启后继续 */
    private fun schedule() {
        if (jobs.getPendingJob(CHECK_JOB_ID)?.intervalMillis == BACKGROUND_CHECK.toMillis()) return
        jobs.schedule(
            JobInfo.Builder(CHECK_JOB_ID, ComponentName(context, InboxCheckService::class.java))
                .setPeriodic(BACKGROUND_CHECK.toMillis())
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPersisted(true)
                .build(),
        )
    }

    private fun channel(kind: InboxKind): NotificationChannelCompat =
        NotificationChannelCompat.Builder(kind.channelId, kind.importance)
            .setName(kind.label)
            .setVibrationEnabled(kind.importance >= NotificationManagerCompat.IMPORTANCE_DEFAULT)
            .setShowBadge(true)
            .build()

    companion object {
        /** 这次打开 app 是不是点了通知，点的是哪一条通知要去的地方；不是时为 null */
        fun targetOf(intent: Intent): NotificationTarget? = when (val open = intent.getStringExtra(EXTRA_OPEN)) {
            null -> null
            OPEN_CHAT -> NotificationTarget.Chat(intent.getLongExtra(EXTRA_UID, 0), intent.getStringExtra(EXTRA_NAME))
            OPEN_MESSAGES -> NotificationTarget.Messages
            else -> NoticeTab.entries.firstOrNull { it.name == open }?.let(NotificationTarget::Notices)
        }
    }
}
