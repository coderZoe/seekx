package com.coderzoe.seekx.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import java.io.IOException

/** 在后台线程发一个原生请求，用 read 读回答；网络出错时记下是哪个地址、什么错（[Diagnostics.networkFailed]），再照常抛出 */
internal suspend fun <T> OkHttpClient.call(request: Request, read: (Response) -> T): T = withContext(Dispatchers.IO) {
    try {
        newCall(request).execute().use(read)
    } catch (e: IOException) {
        Diagnostics.networkFailed(request.url.host + request.url.encodedPath, "${e.javaClass.simpleName}：${e.message}")
        throw e
    }
}
