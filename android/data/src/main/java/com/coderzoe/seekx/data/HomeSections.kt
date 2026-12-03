package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.HomeSection
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

private const val LOGIN_MESSAGE = "登录后才能选首页显示的版块"

/** 首页显示的版块知道没有 */
sealed interface ChosenSections {
    /** 还不知道：还没取过，或者正在取 */
    data object Unknown : ChosenSections

    /** 没取到，reason 是给用户看的原因 */
    class Failed internal constructor(val reason: String) : ChosenSections

    /** 能选的分区和现在显不显示 */
    data class Known internal constructor(val sections: List<HomeSection>) : ChosenSections
}

/**
 * 自定义首页版块，照网页设置页的同名一栏：站点允许自己选的分区在不在首页"全部"里显示，存在站点上，拨一下开关就发一次。
 * 取到的放在内存里，属于登录的账号：进"我"页时 [refresh] 一遍，通用设置页直接用；改的时候先照改的样子记下，发完再 [refresh]
 */
class HomeSections internal constructor(
    private val site: SiteClient,
    private val categories: Categories,
    private val sessionStore: SessionStore,
    scope: CoroutineScope,
) {
    private val state = AccountState<ChosenSections>(sessionStore, scope) { ChosenSections.Unknown }
    private val loading = Mutex()
    private val changed = MutableSharedFlow<Unit>(extraBufferCapacity = 1)

    /** 首页显示的版块，只放在内存里 */
    val sections: StateFlow<ChosenSections> = state.value

    /** 改成功一次就来一次，首页"全部"收到后从头取 */
    val changes: SharedFlow<Unit> = changed

    /** 向站点查一次，结果写进内存：进"我"页时、改完以后、取不到点重试时调用；取不到时已知的照旧，还不知道时记成 [ChosenSections.Failed] */
    suspend fun refresh() = loading.withLock { fetch() }

    /** 内存里还没有时查一次，进通用设置页时调用 */
    suspend fun ensure() = loading.withLock { if (sections.value !is ChosenSections.Known) fetch() }

    /** 让分区 category 在首页显示或不显示：先照改的样子记下，站点拒绝时改回去并抛出 SiteRefusal；发完不管成没成都照网页 [refresh] 一遍 */
    suspend fun set(category: String, shown: Boolean) {
        sessionStore.requireUser(LOGIN_MESSAGE)
        val owner = sessionStore.identity
        state.update(owner) { it.with(category, shown) }
        try {
            NodeSeek.checkHomeSectionSaved(site.post(NodeSeek.homeSectionRequest(category, shown)))
            changed.tryEmit(Unit)
        } catch (e: Exception) {
            state.update(owner) { it.with(category, !shown) }
            throw e
        } finally {
            withContext(NonCancellable) { refresh() }
        }
    }

    private suspend fun fetch() {
        val owner = sessionStore.identity
        state.update(owner) { if (it is ChosenSections.Failed) ChosenSections.Unknown else it }
        val next = try {
            sessionStore.requireUser(LOGIN_MESSAGE)
            categories.ensureKnown()
            val known = categories.all.value
            ChosenSections.Known(site.read(NodeSeek.HOME_SECTIONS_URL) { NodeSeek.parseHomeSections(it, known) })
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Diagnostics.failed("取首页显示的版块", e)
            ChosenSections.Failed(e.userMessage())
        }
        state.update(owner) { if (next is ChosenSections.Failed && it is ChosenSections.Known) it else next }
    }
}

/** 照改的样子记下一个分区显不显示，还不知道时不记 */
private fun ChosenSections.with(category: String, shown: Boolean): ChosenSections = when (this) {
    is ChosenSections.Known -> ChosenSections.Known(sections.map { if (it.category.key == category) it.copy(shown = shown) else it })
    else -> this
}
