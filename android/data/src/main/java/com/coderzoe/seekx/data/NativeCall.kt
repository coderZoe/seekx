package com.coderzoe.seekx.data

import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody
import okhttp3.Response
import okio.BufferedSink

/** 在后台线程发一个原生请求，用 read 读回答；网络出错时记下是哪个地址、什么错（[Diagnostics.networkFailed]），再照常抛出 */
internal suspend fun <T> OkHttpClient.call(request: Request, read: (Response) -> T): T = withContext(Dispatchers.IO) {
    try {
        newCall(request).execute().use(read)
    } catch (e: IOException) {
        Diagnostics.networkFailed(request.url.host + request.url.encodedPath, "${e.javaClass.simpleName}：${e.message}")
        throw e
    }
}

/** 请求没连上、没握完手就出错时抛出 [NeverReached]，和发出去以后断了的分开：连上以后才会走到网络拦截器，看走没走到就知道 */
internal fun OkHttpClient.Builder.tellNeverReached(): OkHttpClient.Builder = this
    .addInterceptor { chain ->
        val progress = Progress()
        try {
            chain.proceed(chain.request().newBuilder().tag(Progress::class.java, progress).build())
        } catch (e: IOException) {
            throw if (progress.connected) e else NeverReached(e)
        }
    }
    .addNetworkInterceptor { chain ->
        chain.request().tag(Progress::class.java)?.connected = true
        chain.proceed(chain.request())
    }

/** 一个请求走到哪了：connected 表示连上过，可能已经发出去 */
private class Progress(@Volatile var connected: Boolean = false)

/**
 * 写请求的内容用它包一层，保证只发一次：连接断开时 OkHttp 会把发过的请求自动再发一遍，而站点可能已经收下了，回复、转账就成了两次。
 * 标成只发一次以后，还没发出去时连不上照样换地址再连，发出去以后断开就报错
 */
internal fun RequestBody.sentOnce(): RequestBody {
    val body = this
    return object : RequestBody() {
        override fun contentType() = body.contentType()

        override fun contentLength() = body.contentLength()

        override fun isOneShot() = true

        override fun writeTo(sink: BufferedSink) = body.writeTo(sink)
    }
}
