package com.coderzoe.seekx.editor

import android.net.Uri
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.ImageHost
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** 编辑时上传图片：选好的图片按顺序一张张传到 NodeImage，传完一张就把它的 Markdown 插到光标处；scope 要比编辑页活得久，没传完的照样插进草稿 */
class ImageUploads(private val host: ImageHost, scope: CoroutineScope) {
    private val order = Mutex()
    private val uploading = Work(scope, Throwable::userMessage) { error = it }

    internal val authorization = ImageHostAuth(host, scope)

    var error by mutableStateOf<String?>(null)
        private set

    /** 还没传完的张数 */
    val waiting: Int get() = uploading.active

    internal fun upload(text: TextFieldState, uris: List<Uri>) {
        if (uris.isEmpty()) return
        error = null
        uris.forEach { uri ->
            uploading.launch { order.withLock { text.insertSnippet(NodeSeek.imageSnippet(host.upload(uri))) } }
        }
    }

    internal fun dismissError() {
        error = null
    }
}
