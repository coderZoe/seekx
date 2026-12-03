package com.coderzoe.seekx.feature.account

import android.content.Context
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.DialogAction
import com.google.android.play.core.appupdate.AppUpdateInfo
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallState
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import com.google.android.play.core.ktx.requestAppUpdateInfo
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/** 新版本走到哪一步：没在更新、正在问 Play、下载中（progress 是 0 到 1，还不知道总大小时为 null）、下好了等安装、下载失败 */
sealed interface UpdateState {
    data object Idle : UpdateState
    data object Checking : UpdateState
    data class Downloading(val progress: Float?) : UpdateState
    data object Downloaded : UpdateState
    data object Failed : UpdateState
}

/** 点"检查更新"的结果：已是最新；问不了 Play（没装 Play 商店、不是从 Play 装的）；Play 在 [PLAY_ANSWER_TIMEOUT_MS] 内没回答（连不上 Google）；其余由 Play 的确认框和 [AppUpdates.state] 接着显示 */
enum class CheckResult { Latest, NoPlay, NoAnswer, Handled }

/** 问 Play 得到的：更新情况；问不了；没回答 */
private sealed interface PlayAnswer {
    class Answered(val info: AppUpdateInfo) : PlayAnswer

    data object Unavailable : PlayAnswer

    data object Silent : PlayAnswer
}

/**
 * 检查更新：Google Play 的应用内更新，后台下载。关于页点"检查更新"时问手机上的 Play 有没有新版本，
 * 有就弹 Play 自己的确认框，用户同意后 Play 在后台下载，断点续传、安装包的清理都由 Play 管；下载进度给关于页那一行用，
 * 下好了由 app 最外层的 [UpdatePrompt] 问要不要安装，安装也由 Play 完成，装好后 app 重启。Play 不给新版本的版本号和更新说明
 */
class AppUpdates(context: Context) {
    private val manager = AppUpdateManagerFactory.create(context)

    var state by mutableStateOf<UpdateState>(UpdateState.Idle)
        private set

    /** 下好了的提示用户点过"稍后"：回到前台前不再弹 */
    internal var promptDismissed by mutableStateOf(false)
        private set

    init {
        manager.registerListener(::follow)
    }

    /** 问 Play 有没有新版本：有就弹 Play 的确认框；已经在下或已经下好就照实显示 */
    suspend fun check(launcher: ActivityResultLauncher<IntentSenderRequest>): CheckResult {
        state = UpdateState.Checking
        val answer = try {
            askPlay()
        } finally {
            state = UpdateState.Idle
        }
        val info = when (answer) {
            is PlayAnswer.Answered -> answer.info
            PlayAnswer.Unavailable -> return CheckResult.NoPlay
            PlayAnswer.Silent -> return CheckResult.NoAnswer
        }
        if (take(info)) return CheckResult.Handled
        if (info.updateAvailability() != UpdateAvailability.UPDATE_AVAILABLE || !info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE)) return CheckResult.Latest
        manager.startUpdateFlowForResult(info, launcher, AppUpdateOptions.newBuilder(AppUpdateType.FLEXIBLE).build())
        return CheckResult.Handled
    }

    /** 交给 Play 安装下好的新版本，装好后 app 重启 */
    fun install() {
        manager.completeUpdate()
    }

    internal fun dismissPrompt() {
        promptDismissed = true
    }

    /** 回到前台：上次没装的又可以提示；看看 Play 那边是不是正在下或已经下好（比如下载时 app 被关掉过），Play 问不了或没回答就算了 */
    internal suspend fun refresh() {
        promptDismissed = false
        (askPlay() as? PlayAnswer.Answered)?.let { take(it.info) }
    }

    /**
     * 问 Play 这个 app 的更新情况，最多等 [PLAY_ANSWER_TIMEOUT_MS]。没装 Play 商店、Play 太旧、连不上 Play 的服务时，库抛的错误不止一种
     * （连不上服务时抛的是库内部的错误，不是 InstallException），对 app 来说都是问不了
     */
    private suspend fun askPlay(): PlayAnswer = try {
        withTimeoutOrNull(PLAY_ANSWER_TIMEOUT_MS) { PlayAnswer.Answered(manager.requestAppUpdateInfo()) } ?: PlayAnswer.Silent
    } catch (e: CancellationException) {
        throw e
    } catch (_: Exception) {
        PlayAnswer.Unavailable
    }

    /** Play 那边正在下或已经下好时照它显示，返回是不是这两种 */
    private fun take(info: AppUpdateInfo): Boolean {
        state = when (info.installStatus()) {
            InstallStatus.PENDING, InstallStatus.DOWNLOADING -> UpdateState.Downloading(fraction(info.bytesDownloaded(), info.totalBytesToDownload()))
            InstallStatus.DOWNLOADED -> UpdateState.Downloaded
            else -> return false
        }
        return true
    }

    private fun follow(install: InstallState) {
        state = when (install.installStatus()) {
            InstallStatus.PENDING, InstallStatus.DOWNLOADING -> UpdateState.Downloading(fraction(install.bytesDownloaded(), install.totalBytesToDownload()))
            InstallStatus.DOWNLOADED -> UpdateState.Downloaded
            InstallStatus.FAILED -> UpdateState.Failed
            InstallStatus.CANCELED -> UpdateState.Idle
            else -> state
        }
    }

    private fun fraction(done: Long, total: Long): Float? = if (total > 0) done.toFloat() / total else null
}

/** 新版本下好了时弹框问要不要安装，放在 app 最外层，在哪一页都弹；点"稍后"这次不再弹，关于页那一行还能点安装，回到前台时再提示 */
@Composable
fun UpdatePrompt(updates: AppUpdates) {
    val scope = rememberCoroutineScope()
    LifecycleResumeEffect(updates) {
        val refresh = scope.launch { updates.refresh() }
        onPauseOrDispose { refresh.cancel() }
    }
    if (updates.state == UpdateState.Downloaded && !updates.promptDismissed) {
        Alert(
            onDismiss = updates::dismissPrompt,
            title = "新版本已下载好",
            actions = listOf(DialogAction("稍后") {}, DialogAction("安装", onClick = updates::install)),
        )
    }
}
