package com.coderzoe.seekx.ui

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/** 要等站点回答的事情：标记正在做、在 scope 里做、接住错误，出错时用 errorText 写成给用户看的原因交给 onError；[start] 正在做时不理，[restart] 停掉还没做完的那次重新做，[launch] 和别的同时做 */
@Stable
class Work(private val scope: CoroutineScope, private val errorText: (Exception) -> String, private val onError: (String) -> Unit) {
    private var job: Job? = null

    /** 正在做的件数 */
    var active by mutableIntStateOf(0)
        private set

    /** 有一件正在做 */
    val running: Boolean get() = active > 0

    fun start(task: suspend () -> Unit) {
        if (!running) job = launch(task)
    }

    fun restart(task: suspend () -> Unit) {
        job?.cancel()
        job = launch(task)
    }

    fun launch(task: suspend () -> Unit): Job {
        active++
        return scope.launch {
            try {
                task()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                onError(errorText(e))
            } finally {
                active--
            }
        }
    }
}
