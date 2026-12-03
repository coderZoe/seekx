package com.coderzoe.seekx.feature.account

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.coderzoe.seekx.data.Appearance
import com.coderzoe.seekx.data.Attendance
import com.coderzoe.seekx.data.HomeSections
import com.coderzoe.seekx.data.LocalCache
import com.coderzoe.seekx.data.Login
import com.coderzoe.seekx.data.Members
import com.coderzoe.seekx.data.Settings
import com.coderzoe.seekx.data.SiteWork
import com.coderzoe.seekx.data.SwitchResult
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val CACHE_CLEARED = "已清空缓存"

/** "我"页的数据：每次进来时悄悄重新取自己的信息和今天的进度、算一遍本机缓存，下拉时显示转圈；出错原因提示在底部标签共用的 toasts 里。顺带提前取好通用设置要用的首页版块 */
internal class AccountViewModel(
    private val members: Members,
    private val attendance: Attendance,
    private val homeSections: HomeSections,
    private val settings: Settings,
    private val login: Login,
    private val cache: LocalCache,
    private val toasts: ToastState,
) : ViewModel() {
    /** 本机缓存占多少字节，还没算出来时为 null */
    var cacheBytes by mutableStateOf<Long?>(null)
        private set

    private val cacheWork = Work(viewModelScope, Throwable::userMessage, ::showFailure)
    val infoLoading = Work(viewModelScope, Throwable::userMessage, ::showFailure)
    val todayLoading = Work(viewModelScope, Throwable::userMessage, ::showFailure)
    private var pulled by mutableStateOf(false)

    val refreshing: Boolean get() = pulled && (infoLoading.running || todayLoading.running)

    fun load(uid: Long) {
        pulled = false
        fetch(uid)
    }

    fun refresh(uid: Long) {
        pulled = true
        fetch(uid)
    }

    fun setAppearance(appearance: Appearance) = settings.setAppearance(appearance)

    /** 正在用记住的密码自动重新登录当前账号 */
    var relogging by mutableStateOf(false)
        private set

    /** 当前账号 uid 登录已失效时重新登录：和切换账号一样先用记住的密码自动登录，登录不了时调 onNeedsLogin（参数是要告诉用户的原因） */
    fun relogin(uid: Long, onNeedsLogin: (String?) -> Unit) {
        if (relogging) return
        relogging = true
        viewModelScope.launch {
            val result = login.switchTo(uid)
            relogging = false
            if (result is SwitchResult.NeedsLogin) onNeedsLogin(result.note)
        }
    }

    fun logout() = login.logout()

    /** 算一遍本机缓存占多少，"我"页显示时调用 */
    fun measureCache() {
        cacheWork.restart { cacheBytes = cache.bytes() }
    }

    fun clearCache() {
        cacheWork.restart {
            cache.clear()
            cacheBytes = cache.bytes()
            toasts.show(Toast.done(CACHE_CLEARED))
        }
    }

    /** 取我的资料、今天的进度和首页版块；登录已失效时只取资料（谁都能看），后两样要登录才取得到 */
    private fun fetch(uid: Long) {
        infoLoading.restart { members.load(uid) }
        if (login.session.value.user == null) return
        todayLoading.restart { attendance.refreshToday() }
        viewModelScope.launch { withContext(SiteWork.prefetch("首页版块")) { homeSections.refresh() } }
    }

    private fun showFailure(reason: String) {
        toasts.show(Toast.failed(reason))
    }
}
