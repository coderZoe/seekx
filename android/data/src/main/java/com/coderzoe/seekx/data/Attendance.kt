package com.coderzoe.seekx.data

import android.content.SharedPreferences
import com.coderzoe.seekx.core.CheckInBoard
import com.coderzoe.seekx.core.CheckInKind
import com.coderzoe.seekx.core.CheckInResult
import com.coderzoe.seekx.core.FreeLikes
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.TodayProgress
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.withContext

private const val AUTO_KEY = "auto_check_in"
private const val RANDOM_KEY = "check_in_random"

/** 自动签到的设置，按账号记：开没开，签哪种 */
data class AutoCheckIn(val enabled: Boolean, val kind: CheckInKind)

/** 按账号存在本机的自动签到设置：没存过时是手动、签哪种是试试手气；没登录时为 null */
internal fun autoCheckInSetting(storage: AccountStorage): AccountValue<AutoCheckIn?> = storage.value(loggedOut = null, read = ::readAuto) { editor, value ->
    if (value != null) editor.putBoolean(AUTO_KEY, value.enabled).putBoolean(RANDOM_KEY, value.kind == CheckInKind.Random)
}

private fun readAuto(preferences: SharedPreferences): AutoCheckIn {
    val kind = if (preferences.getBoolean(RANDOM_KEY, true)) CheckInKind.Random else CheckInKind.Fixed
    return AutoCheckIn(preferences.getBoolean(AUTO_KEY, false), kind)
}

/** 签到、今天的进度和今天的签到排行榜，和网页一致：进度和排行榜第一页一起取、只放在内存里；开着自动签到时，每次取到进度发现还没签就在后台签一次 */
class Attendance internal constructor(
    private val site: SiteClient,
    private val sessionStore: SessionStore,
    storage: AccountStorage,
    private val wallet: Wallet,
    private val scope: CoroutineScope,
) {
    private val todayState = AccountState<TodayProgress?>(sessionStore, scope) { null }
    private val boardState = AccountState<CheckInBoard?>(sessionStore, scope) { null }
    private val auto = autoCheckInSetting(storage)
    private val autoSigning = Mutex()

    /** 今天的进度，没登录或还没取到时为 null */
    val today: StateFlow<TodayProgress?> = todayState.value

    /** 今天签到排行榜的第一页，和今天的进度一起取；没登录或还没取到时为 null。后面的页见 [boardPage] */
    val board: StateFlow<CheckInBoard?> = boardState.value

    /** 当前账号的自动签到设置，没登录时为 null */
    val autoCheckIn: StateFlow<AutoCheckIn?> = auto.state

    /** 打开 app、登录、重新登录时，登录着的账号开着自动签到就取一次今天的进度，没签的话由 [refreshToday] 接着签 */
    init {
        sessionStore.followLogin(scope) { uid ->
            if (uid?.let(auto::of)?.enabled != true) return@followLogin
            try {
                withContext(SiteWork.prefetch("自动签到前取今天的进度")) { refreshToday() }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Diagnostics.failed("自动签到前取今天的进度", e)
            }
        }
    }

    /** 重新取今天的进度和排行榜第一页，返回排行榜第一页；开着自动签到、今天还没签时在后台签一次，不等它签完 */
    suspend fun refreshToday(): CheckInBoard {
        val board = fetchToday()
        checkInIfDue()
        return board
    }

    /** 今天签到排行榜的第 page 页，从 2 起，第一页由 [refreshToday] 取 */
    suspend fun boardPage(page: Int): CheckInBoard = site.read(NodeSeek.checkInBoardUrl(page)) { NodeSeek.parseCheckInBoard(it, page) }

    /** 投喂鸡腿前查今天的免费次数，和网页一样每次现查 */
    suspend fun freeLikes(): FreeLikes = site.read(NodeSeek.FREE_LIKE_URL, parse = NodeSeek::parseFreeLikes)

    /** 签到，签上时钱包里的鸡腿数换成签到后的数；站点回答了之后今天的进度变了，由调用的地方接着 [refreshToday] */
    suspend fun checkIn(kind: CheckInKind): CheckInResult {
        sessionStore.requireUser("登录后才能签到")
        val owner = sessionStore.identity
        val result = NodeSeek.parseCheckIn(site.post(NodeSeek.checkInRequest(kind)))
        if (result is CheckInResult.Done) result.coin?.let { coin -> wallet.adjust(owner) { it.copy(coin = coin) } }
        return result
    }

    /** 选签到方式：kind 为 null 是手动（关掉自动签到，记着上次选的那种），不为 null 是用这种自动签到，今天还没签就马上在后台签一次 */
    fun setCheckInWay(kind: CheckInKind?) {
        saveAuto { if (kind == null) it.copy(enabled = false) else AutoCheckIn(enabled = true, kind = kind) }
        checkInIfDue()
    }

    private suspend fun fetchToday(): CheckInBoard {
        sessionStore.requireUser("登录后才能看今天的进度")
        val owner = sessionStore.identity
        val (progress, board) = site.read(listOf(NodeSeek.TODAY_PROGRESS_URL, NodeSeek.checkInBoardUrl(1))) { (progress, board) ->
            val first = NodeSeek.parseCheckInBoard(board, 1)
            NodeSeek.parseTodayProgress(progress, first) to first
        }
        todayState.update(owner) { progress }
        boardState.update(owner) { board }
        return board
    }

    /** 开着自动签到、进度说今天还没签时，在后台签一次再重新取进度；同一时间只签一份，结果和失败原因只记日志 */
    private fun checkInIfDue() {
        val kind = autoCheckIn.value?.takeIf { it.enabled }?.kind ?: return
        today.value?.takeIf { it.checkIn == null } ?: return
        scope.launch(SiteWork.prefetch("自动签到")) {
            if (!autoSigning.tryLock()) return@launch
            try {
                val result = checkIn(kind)
                if (result is CheckInResult.Refused) Diagnostics.refused("自动签到", result.reason)
                fetchToday()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Diagnostics.failed("自动签到", e)
            } finally {
                autoSigning.unlock()
            }
        }
    }

    private fun saveAuto(change: (AutoCheckIn) -> AutoCheckIn) {
        auto.state.value?.let { auto.set(change(it)) }
    }
}
