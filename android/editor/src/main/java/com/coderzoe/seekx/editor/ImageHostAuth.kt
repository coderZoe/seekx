package com.coderzoe.seekx.editor

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.data.ImageHost
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.StateFlow

/** 当前账号授权 NodeImage 图床：授权过没有、正在授权、授权失败的原因。用户在原生对话框里确认，授权在后台完成 */
class ImageHostAuth(private val host: ImageHost, scope: CoroutineScope) {
    private val work = Work(scope, Throwable::userMessage) { error = it }

    var error by mutableStateOf<String?>(null)
        private set

    /** 在这里授权成功的次数，每成功一次加一；对话框看到它变了就收起，转屏后也认得出 */
    var successes by mutableIntStateOf(0)
        private set

    val authorizing: Boolean get() = work.running

    /** 当前账号授权过没有，授权过就能直接上传和管理图片；授权成功、密钥用不了、换账号时跟着变 */
    val authorized: StateFlow<Boolean> get() = host.authorized

    /** 用户在对话框里确认授权后调用 */
    fun authorize() = work.start {
        error = null
        host.authorize()
        successes++
    }
}
